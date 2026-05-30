data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# --- VPC ---
resource "aws_vpc" "onprem" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "onprem-vpc" }
}

resource "aws_internet_gateway" "onprem" {
  vpc_id = aws_vpc.onprem.id
  tags   = { Name = "onprem-igw" }
}

# --- Subnets (2 AZs for ALB) ---
resource "aws_subnet" "onprem" {
  count                   = 2
  vpc_id                  = aws_vpc.onprem.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = { Name = "onprem-subnet-${local.azs[count.index]}" }
}

# --- Route Table ---
resource "aws_route_table" "onprem" {
  vpc_id = aws_vpc.onprem.id
  tags   = { Name = "onprem-rt" }
}

resource "aws_route" "onprem_internet" {
  route_table_id         = aws_route_table.onprem.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.onprem.id
}

resource "aws_route_table_association" "onprem" {
  count          = 2
  subnet_id      = aws_subnet.onprem[count.index].id
  route_table_id = aws_route_table.onprem.id
}

# --- Elastic IP for VPN endpoint (simulates on-prem public IP) ---
resource "aws_eip" "vpn_endpoint" {
  domain = "vpc"
  tags   = { Name = "onprem-vpn-eip" }

  # EIPs must be released before the IGW can be detached.
  # depends_on here means: create EIP after IGW, destroy EIP before IGW.
  depends_on = [aws_internet_gateway.onprem]
}

# --- Elastic IP for Grafana ---
resource "aws_eip" "grafana" {
  domain = "vpc"
  tags   = { Name = "onprem-grafana-eip" }

  depends_on = [aws_internet_gateway.onprem]
}
