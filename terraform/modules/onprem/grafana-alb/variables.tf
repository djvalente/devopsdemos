variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "cloud_vpc_cidr" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "grafana_private_ip" {
  type = string
}
