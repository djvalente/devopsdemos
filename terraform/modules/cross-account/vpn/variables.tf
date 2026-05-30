variable "cloud_vpn_gateway_id" {
  type = string
}

variable "onprem_public_ip" {
  type = string
}

variable "onprem_vpc_cidr" {
  type = string
}

variable "cloud_vpc_cidr" {
  type = string
}

variable "onprem_route_table_id" {
  type = string
}

variable "vpn_instance_eni_id" {
  type = string
}

variable "tunnel1_cidr" {
  type = string
}

variable "tunnel2_cidr" {
  type = string
}

variable "config_bucket" {
  description = "S3 bucket for VPN config files"
  type        = string
}
