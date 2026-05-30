data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# --- VPC ---
resource "aws_vpc" "cloud" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "cloud-vpc" }
}

resource "aws_internet_gateway" "cloud" {
  vpc_id = aws_vpc.cloud.id
  tags   = { Name = "cloud-igw" }
}

# --- Public Subnets (ALB) ---
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.cloud.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "cloud-public-${local.azs[count.index]}" }
}

# --- Private Subnets (k3s agent nodes) ---
resource "aws_subnet" "private" {
  count             = 2
  vpc_id            = aws_vpc.cloud.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone = local.azs[count.index]

  tags = { Name = "cloud-private-${local.azs[count.index]}" }
}

# --- NAT Gateway ---
resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = { Name = "cloud-nat-eip" }
}

resource "aws_nat_gateway" "cloud" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  tags          = { Name = "cloud-nat" }
}

# --- Route Tables ---
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.cloud.id
  tags   = { Name = "cloud-public-rt" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.cloud.id
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.cloud.id
  tags   = { Name = "cloud-private-rt" }
}

resource "aws_route" "private_nat" {
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.cloud.id
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# --- VPN Gateway ---
resource "aws_vpn_gateway" "cloud" {
  vpc_id = aws_vpc.cloud.id
  tags   = { Name = "cloud-vgw" }
}

resource "aws_vpn_gateway_route_propagation" "private" {
  vpn_gateway_id = aws_vpn_gateway.cloud.id
  route_table_id = aws_route_table.private.id
}

resource "aws_vpn_gateway_route_propagation" "public" {
  vpn_gateway_id = aws_vpn_gateway.cloud.id
  route_table_id = aws_route_table.public.id
}

# --- Security Group for cloud k3s agents ---
resource "aws_security_group" "k3s_agents" {
  name_prefix = "cloud-k3s-agents-"
  vpc_id      = aws_vpc.cloud.id

  # Kubelet API — from control plane (on-prem) and other nodes
  ingress {
    from_port   = 10250
    to_port     = 10250
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr, var.vpc_cidr]
    description = "Kubelet API from cluster nodes"
  }

  # Flannel VXLAN — cluster overlay network
  ingress {
    from_port   = 8472
    to_port     = 8472
    protocol    = "udp"
    cidr_blocks = [var.onprem_vpc_cidr, var.vpc_cidr]
    description = "Flannel VXLAN overlay"
  }

  # NodePort 30080 — ALB health checks + on-prem via VPN
  ingress {
    from_port   = 30080
    to_port     = 30080
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr, var.onprem_vpc_cidr]
    description = "NodePort for web workload (ALB + on-prem)"
  }

  # Node Exporter — Prometheus scrapes this from on-prem
  ingress {
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr]
    description = "Node Exporter metrics (Prometheus)"
  }

  # SSH — admin IP + on-prem via VPN + cloud VPC
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr, var.vpc_cidr]
    description = "SSH from admin, on-prem, or cloud VPC"
  }

  # ICMP — from cluster nodes and admin for troubleshooting
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr, var.vpc_cidr]
    description = "ICMP ping"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "cloud-k3s-agents-sg" }
}
