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

resource "tls_private_key" "cloud_agents" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "cloud_agents" {
  key_name   = "cloud-k3s-agents-key"
  public_key = tls_private_key.cloud_agents.public_key_openssh
}

# --- Cloud k3s Agent Nodes (join on-prem control plane via VPN) ---
resource "aws_instance" "k3s_agent" {
  count                  = var.agent_count
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_ids[count.index % length(var.subnet_ids)]
  key_name               = aws_key_pair.cloud_agents.key_name
  vpc_security_group_ids = [var.security_group_id]

  user_data = templatefile("${path.module}/templates/k3s-cloud-agent.sh.tpl", {
    k3s_token     = var.k3s_token
    k3s_server_ip = var.k3s_server_ip
  })

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = { Name = "cloud-k3s-agent-${count.index}" }
}
