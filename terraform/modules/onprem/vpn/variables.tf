variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "key_name" {
  description = "SSH key pair name (shared with on-prem k8s module)"
  type        = string
}

variable "vpn_eip_id" {
  type = string
}

variable "cloud_vpc_cidr" {
  type = string
}

variable "onprem_vpc_cidr" {
  type = string
}

variable "admin_cidr" {
  description = "Admin IP CIDR for SSH access"
  type        = string
}

variable "region" {
  description = "AWS region for S3 access"
  type        = string
  default     = "us-east-1"
}
