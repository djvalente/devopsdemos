variable "cloud_region" {
  description = "AWS region for the cloud account"
  type        = string
  default     = "us-east-1"
}

variable "onprem_region" {
  description = "AWS region for the simulated on-prem account"
  type        = string
  default     = "us-east-1"
}

variable "cloud_vpc_cidr" {
  description = "CIDR block for the cloud VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "onprem_vpc_cidr" {
  description = "CIDR block for the simulated on-prem VPC"
  type        = string
  default     = "10.1.0.0/16"
}

variable "cloud_profile" {
  description = "AWS CLI profile for the cloud account"
  type        = string
  default     = "cloud"
}

variable "onprem_profile" {
  description = "AWS CLI profile for the simulated on-prem account"
  type        = string
  default     = "onprem"
}

variable "k3s_token" {
  description = "Shared token for k3s cluster join"
  type        = string
  default     = "hybrid-sim-token-change-me"
  sensitive   = true
}

variable "instance_type" {
  description = "EC2 instance type for on-prem k8s nodes"
  type        = string
  default     = "t3.small"
}

variable "vpn_tunnel_cidr_1" {
  description = "CIDR for VPN tunnel 1"
  type        = string
  default     = "169.254.10.0/30"
}

variable "vpn_tunnel_cidr_2" {
  description = "CIDR for VPN tunnel 2"
  type        = string
  default     = "169.254.10.4/30"
}

variable "admin_cidr" {
  description = "Your public IP CIDR for SSH and Grafana access"
  type        = string
  default     = "77.54.230.119/32"
}
