# --- Customer Gateway (represents on-prem VPN endpoint) ---
resource "aws_customer_gateway" "onprem" {
  provider   = aws.cloud
  bgp_asn    = 65000
  ip_address = var.onprem_public_ip
  type       = "ipsec.1"

  tags = { Name = "onprem-cgw" }
}

# --- VPN Connection ---
resource "aws_vpn_connection" "cloud_to_onprem" {
  provider            = aws.cloud
  vpn_gateway_id      = var.cloud_vpn_gateway_id
  customer_gateway_id = aws_customer_gateway.onprem.id
  type                = "ipsec.1"
  static_routes_only  = true

  tunnel1_inside_cidr = var.tunnel1_cidr
  tunnel2_inside_cidr = var.tunnel2_cidr

  tags = { Name = "cloud-to-onprem-vpn" }
}

# --- Static route for on-prem CIDR ---
resource "aws_vpn_connection_route" "onprem_cidr" {
  provider               = aws.cloud
  vpn_connection_id      = aws_vpn_connection.cloud_to_onprem.id
  destination_cidr_block = var.onprem_vpc_cidr
}

# --- On-prem side: route to cloud VPC via VPN instance ---
resource "aws_route" "onprem_to_cloud" {
  provider               = aws.onprem
  route_table_id         = var.onprem_route_table_id
  destination_cidr_block = var.cloud_vpc_cidr
  network_interface_id   = var.vpn_instance_eni_id
}

# --- Upload strongSwan config to S3 ---
# Only tunnel2 is active (auto=start). Tunnel1 is standby (auto=route)
# to avoid dual-tunnel routing conflicts where outbound goes through
# one tunnel but inbound arrives on the other.

resource "aws_s3_object" "ipsec_conf" {
  provider = aws.onprem
  bucket   = var.config_bucket
  key      = "ipsec.conf"
  content  = <<-EOF
config setup
    charondebug="ike 2, knl 2, cfg 2, net 2"
    uniqueids=no

conn aws-tunnel2
    auto=start
    type=tunnel
    authby=secret
    left=%defaultroute
    leftid=${var.onprem_public_ip}
    leftsubnet=${var.onprem_vpc_cidr}
    right=${aws_vpn_connection.cloud_to_onprem.tunnel2_address}
    rightsubnet=${var.cloud_vpc_cidr}
    ike=aes256-sha256-modp2048!
    esp=aes256-sha256-modp2048!
    keyexchange=ikev2
    ikelifetime=28800s
    lifetime=3600s
    dpddelay=10s
    dpdtimeout=30s
    dpdaction=restart
  EOF
}

resource "aws_s3_object" "ipsec_secrets" {
  provider = aws.onprem
  bucket   = var.config_bucket
  key      = "ipsec.secrets"
  content  = <<-EOF
${var.onprem_public_ip} ${aws_vpn_connection.cloud_to_onprem.tunnel2_address} : PSK "${aws_vpn_connection.cloud_to_onprem.tunnel2_preshared_key}"
  EOF
}
