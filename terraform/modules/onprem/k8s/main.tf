data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# --- SSH Key ---
resource "tls_private_key" "onprem" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "onprem" {
  key_name   = "onprem-k8s-key"
  public_key = tls_private_key.onprem.public_key_openssh
}

# ============================================================
# k3s Server (Control Plane) Security Group
# ============================================================
resource "aws_security_group" "k3s_server" {
  name_prefix = "onprem-k3s-server-"
  vpc_id      = var.vpc_id

  # SSH — admin IP + on-prem VPC
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "SSH from admin and on-prem"
  }

  # k8s API — admin (kubectl), on-prem nodes, cloud agents via VPN
  ingress {
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "Kubernetes API"
  }

  # Kubelet API
  ingress {
    from_port   = 10250
    to_port     = 10250
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "Kubelet API from cluster nodes"
  }

  # Flannel VXLAN
  ingress {
    from_port   = 8472
    to_port     = 8472
    protocol    = "udp"
    cidr_blocks = [var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "Flannel VXLAN overlay"
  }

  # NodePort 30080 — ALB health checks via VPN + on-prem
  ingress {
    from_port   = 30080
    to_port     = 30080
    protocol    = "tcp"
    cidr_blocks = [var.cloud_vpc_cidr, var.onprem_vpc_cidr]
    description = "NodePort for web workload (ALB targets)"
  }

  # Prometheus NodePort — Grafana scrapes this
  ingress {
    from_port   = 30090
    to_port     = 30090
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr]
    description = "Prometheus NodePort (Grafana)"
  }

  # Loki NodePort — Grafana queries logs through this
  ingress {
    from_port   = 30100
    to_port     = 30100
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr]
    description = "Loki NodePort (Grafana)"
  }

  # ICMP — from cluster nodes and admin for troubleshooting
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "ICMP ping"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "onprem-k3s-server-sg" }
}

# ============================================================
# k3s Agent (Worker) Security Group
# ============================================================
resource "aws_security_group" "k3s_agent" {
  name_prefix = "onprem-k3s-agent-"
  vpc_id      = var.vpc_id

  # SSH — admin IP + on-prem VPC
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "SSH from admin and on-prem"
  }

  # Kubelet API
  ingress {
    from_port   = 10250
    to_port     = 10250
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "Kubelet API from cluster nodes"
  }

  # Flannel VXLAN
  ingress {
    from_port   = 8472
    to_port     = 8472
    protocol    = "udp"
    cidr_blocks = [var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "Flannel VXLAN overlay"
  }

  # NodePort 30080 — ALB health checks via VPN + on-prem
  ingress {
    from_port   = 30080
    to_port     = 30080
    protocol    = "tcp"
    cidr_blocks = [var.cloud_vpc_cidr, var.onprem_vpc_cidr]
    description = "NodePort for web workload (ALB targets)"
  }

  # Node Exporter — Prometheus scrapes this
  ingress {
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.onprem_vpc_cidr]
    description = "Node Exporter metrics (Prometheus)"
  }

  # ICMP — from cluster nodes and admin for troubleshooting
  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr, var.cloud_vpc_cidr]
    description = "ICMP ping"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "onprem-k3s-agent-sg" }
}

# ============================================================
# Grafana Security Group
# ============================================================
resource "aws_security_group" "grafana" {
  name_prefix = "onprem-grafana-"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "SSH from admin and on-prem"
  }

  ingress {
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "Grafana HTTP"
  }

  ingress {
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "ICMP ping"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "onprem-grafana-sg" }
}
