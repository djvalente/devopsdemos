variable "grafana_public_ip" {
  description = "Public IP of the Grafana EC2 instance (EIP)"
  type        = string
}

variable "ssh_private_key" {
  description = "SSH private key for connecting to the Grafana instance"
  type        = string
  sensitive   = true
}

variable "grafana_instance_id" {
  description = "EC2 instance ID of the Grafana server — used to re-run dashboard provisioning when the instance is replaced"
  type        = string
}
