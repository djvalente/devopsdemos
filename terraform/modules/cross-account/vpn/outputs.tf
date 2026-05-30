output "vpn_connection_id" {
  value = aws_vpn_connection.cloud_to_onprem.id
}

output "tunnel1_address" {
  value = aws_vpn_connection.cloud_to_onprem.tunnel1_address
}

output "tunnel1_preshared_key" {
  value     = aws_vpn_connection.cloud_to_onprem.tunnel1_preshared_key
  sensitive = true
}

output "tunnel2_address" {
  value = aws_vpn_connection.cloud_to_onprem.tunnel2_address
}

output "tunnel2_preshared_key" {
  value     = aws_vpn_connection.cloud_to_onprem.tunnel2_preshared_key
  sensitive = true
}
