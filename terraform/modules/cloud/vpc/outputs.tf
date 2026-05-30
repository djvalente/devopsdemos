output "vpc_id" {
  value = aws_vpc.cloud.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "private_subnet_arns" {
  value = aws_subnet.private[*].arn
}

output "vpn_gateway_id" {
  value = aws_vpn_gateway.cloud.id
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}

output "k3s_agents_security_group_id" {
  value = aws_security_group.k3s_agents.id
}

output "nat_gateway_public_ip" {
  value = aws_eip.nat.public_ip
}
