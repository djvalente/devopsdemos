# --- S3 bucket + IAM for VPN config delivery ---

resource "aws_s3_bucket" "vpn_config" {
  bucket_prefix = "vpn-config-"
  force_destroy = true
  tags          = { Name = "vpn-config" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "vpn_config" {
  bucket = aws_s3_bucket.vpn_config.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "vpn_config" {
  bucket                  = aws_s3_bucket.vpn_config.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_iam_role" "vpn_instance" {
  name_prefix = "vpn-instance-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "vpn_s3_read" {
  name_prefix = "vpn-s3-read-"
  role        = aws_iam_role.vpn_instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:GetObject"]
      Resource = "${aws_s3_bucket.vpn_config.arn}/*"
    }]
  })
}

resource "aws_iam_instance_profile" "vpn_instance" {
  name_prefix = "vpn-instance-"
  role        = aws_iam_role.vpn_instance.name
}

# --- AMI lookup ---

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

# --- Security Group for VPN instance ---
resource "aws_security_group" "vpn" {
  name_prefix = "onprem-vpn-"
  vpc_id      = var.vpc_id

  # IKE
  ingress {
    from_port   = 500
    to_port     = 500
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "IKE"
  }

  # NAT-T
  ingress {
    from_port   = 4500
    to_port     = 4500
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "NAT-T"
  }

  # All traffic from cloud VPC (tunneled)
  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.cloud_vpc_cidr]
    description = "All traffic from cloud VPC via tunnel"
  }

  # All traffic from on-prem VPC (forwarding)
  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.onprem_vpc_cidr]
    description = "All traffic from on-prem VPC"
  }

  # SSH — admin IP + on-prem VPC
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr, var.onprem_vpc_cidr]
    description = "SSH from admin and on-prem"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "onprem-vpn-sg" }
}

# --- VPN Gateway Instance (strongSwan) ---
resource "aws_instance" "vpn" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.small"
  subnet_id                   = var.subnet_id
  key_name                    = var.key_name
  vpc_security_group_ids      = [aws_security_group.vpn.id]
  iam_instance_profile        = aws_iam_instance_profile.vpn_instance.name
  associate_public_ip_address = false
  source_dest_check           = false # Critical for routing traffic between VPCs

  user_data = templatefile("${path.module}/templates/strongswan.sh.tpl", {
    cloud_vpc_cidr  = var.cloud_vpc_cidr
    onprem_vpc_cidr = var.onprem_vpc_cidr
    config_bucket   = aws_s3_bucket.vpn_config.id
    region          = var.region
  })

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
  }

  tags = { Name = "onprem-vpn-gateway" }

  lifecycle {
    ignore_changes = [user_data, associate_public_ip_address]
  }
}

# --- Associate the stable EIP ---
resource "aws_eip_association" "vpn" {
  instance_id   = aws_instance.vpn.id
  allocation_id = var.vpn_eip_id
}
