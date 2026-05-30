variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "grafana_instance_type" {
  type    = string
  default = "t3.small"
}

variable "k3s_token" {
  type      = string
  sensitive = true
}

variable "cloud_vpc_cidr" {
  type = string
}

variable "onprem_vpc_cidr" {
  type = string
}

variable "admin_cidr" {
  description = "Admin IP CIDR for SSH and dashboard access"
  type        = string
}

variable "grafana_eip_id" {
  description = "EIP allocation ID for Grafana instance"
  type        = string
}

variable "agent_count" {
  description = "Number of k3s agent (worker) nodes"
  type        = number
  default     = 2
}
