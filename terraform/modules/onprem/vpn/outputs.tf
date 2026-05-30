output "vpn_instance_eni_id" {
  description = "ENI of the VPN instance (used for on-prem route table)"
  value       = aws_instance.vpn.primary_network_interface_id
}

output "config_bucket" {
  description = "S3 bucket containing VPN config files"
  value       = aws_s3_bucket.vpn_config.id
}
