variable "onprem_agent_ip" {
  description = "Private IP of the on-prem k8s agent (destination for ICMP probes)"
  type        = string
}

variable "source_subnet_arns" {
  description = "ARNs of the cloud VPC subnets that will each host a probe"
  type        = list(string)
}
