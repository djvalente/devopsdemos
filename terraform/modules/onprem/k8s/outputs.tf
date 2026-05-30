output "k3s_server_private_ip" {
  value = aws_instance.k3s_server.private_ip
}

output "k3s_server_public_ip" {
  value = aws_instance.k3s_server.public_ip
}

output "k3s_agent_private_ips" {
  value = aws_instance.k3s_agent[*].private_ip
}

output "grafana_public_ip" {
  value = aws_instance.grafana.public_ip
}

output "grafana_private_ip" {
  value = aws_instance.grafana.private_ip
}

output "grafana_instance_id" {
  description = "EC2 instance ID of the Grafana server"
  value       = aws_instance.grafana.id
}

output "key_name" {
  value = aws_key_pair.onprem.key_name
}

output "ssh_private_key" {
  value     = tls_private_key.onprem.private_key_pem
  sensitive = true
}
