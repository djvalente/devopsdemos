variable "subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "k3s_token" {
  type      = string
  sensitive = true
}

variable "k3s_server_ip" {
  description = "Private IP of the on-prem k3s control plane (reachable via VPN)"
  type        = string
}

variable "agent_count" {
  description = "Number of k3s agent nodes in the cloud"
  type        = number
  default     = 2
}
