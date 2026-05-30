output "agent_private_ips" {
  description = "Private IPs of cloud k3s agent nodes"
  value       = aws_instance.k3s_agent[*].private_ip
}

output "ssh_private_key" {
  value     = tls_private_key.cloud_agents.private_key_pem
  sensitive = true
}
