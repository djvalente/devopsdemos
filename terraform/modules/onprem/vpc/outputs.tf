output "vpc_id" {
  value = aws_vpc.onprem.id
}

output "subnet_id" {
  value = aws_subnet.onprem[0].id
}

output "subnet_ids" {
  value = aws_subnet.onprem[*].id
}

output "vpn_eip" {
  value = aws_eip.vpn_endpoint.public_ip
}

output "vpn_eip_id" {
  value = aws_eip.vpn_endpoint.id
}

output "route_table_id" {
  value = aws_route_table.onprem.id
}

output "grafana_eip" {
  value = aws_eip.grafana.public_ip
}

output "grafana_eip_id" {
  value = aws_eip.grafana.id
}
