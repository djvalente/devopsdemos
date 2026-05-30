variable "k3s_server_public_ip" {
  description = "Public IP of the k3s server for SSH access"
  type        = string
}

variable "ssh_private_key" {
  description = "SSH private key to connect to the k3s server"
  type        = string
  sensitive   = true
}

variable "replicas" {
  description = "Number of app replicas"
  type        = number
  default     = 8
}
