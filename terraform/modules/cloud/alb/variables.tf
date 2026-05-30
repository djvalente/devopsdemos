variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "cloud_agent_ips" {
  description = "Private IPs of cloud k3s agent nodes (local to VPC)"
  type        = list(string)
}

variable "onprem_k3s_agent_ips" {
  description = "Private IPs of on-prem k3s agents (routable via VPN)"
  type        = list(string)
}
