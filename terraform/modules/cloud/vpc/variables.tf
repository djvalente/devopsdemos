variable "vpc_cidr" {
  type = string
}

variable "onprem_vpc_cidr" {
  type = string
}

variable "admin_cidr" {
  description = "Admin IP CIDR for SSH access"
  type        = string
}
