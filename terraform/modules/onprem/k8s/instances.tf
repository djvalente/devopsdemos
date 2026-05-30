# --- k3s Control Plane ---
resource "aws_instance" "k3s_server" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  key_name                    = aws_key_pair.onprem.key_name
  vpc_security_group_ids      = [aws_security_group.k3s_server.id]
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/k3s-server.sh.tpl", {
    k3s_token      = var.k3s_token
    cloud_vpc_cidr = var.cloud_vpc_cidr
    pod_cidr       = "10.42.0.0/16"
    service_cidr   = "10.43.0.0/16"
  })

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = { Name = "onprem-k3s-server" }
}

# --- k3s Worker Nodes ---
resource "aws_instance" "k3s_agent" {
  count                       = var.agent_count
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  key_name                    = aws_key_pair.onprem.key_name
  vpc_security_group_ids      = [aws_security_group.k3s_agent.id]
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/k3s-agent.sh.tpl", {
    k3s_token = var.k3s_token
    server_ip = aws_instance.k3s_server.private_ip
  })

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags       = { Name = "onprem-k3s-agent-${count.index}" }
  depends_on = [aws_instance.k3s_server]
}

# --- Grafana Instance ---
resource "aws_instance" "grafana" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.grafana_instance_type
  subnet_id                   = var.subnet_id
  key_name                    = aws_key_pair.onprem.key_name
  vpc_security_group_ids      = [aws_security_group.grafana.id]
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/grafana.sh.tpl", {
    k3s_server_ip = aws_instance.k3s_server.private_ip
  })

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags       = { Name = "onprem-grafana" }
  depends_on = [aws_instance.k3s_server]
}

resource "aws_eip_association" "grafana" {
  instance_id   = aws_instance.grafana.id
  allocation_id = var.grafana_eip_id
}
