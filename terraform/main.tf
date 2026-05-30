# ============================================================
# Account A - Cloud VPC
# ============================================================

module "cloud_vpc" {
  source = "./modules/cloud/vpc"
  providers = {
    aws = aws.cloud
  }

  vpc_cidr        = var.cloud_vpc_cidr
  onprem_vpc_cidr = var.onprem_vpc_cidr
  admin_cidr      = var.admin_cidr
}

# ============================================================
# Account B - Simulated On-Prem VPC
# ============================================================

module "onprem_vpc" {
  source = "./modules/onprem/vpc"
  providers = {
    aws = aws.onprem
  }

  vpc_cidr = var.onprem_vpc_cidr
}

# ============================================================
# Account B - k3s Control Plane + Grafana
# ============================================================

module "onprem_k8s" {
  source = "./modules/onprem/k8s"
  providers = {
    aws = aws.onprem
    tls = tls
  }

  vpc_id          = module.onprem_vpc.vpc_id
  subnet_id       = module.onprem_vpc.subnet_id
  instance_type   = var.instance_type
  k3s_token       = var.k3s_token
  cloud_vpc_cidr  = var.cloud_vpc_cidr
  onprem_vpc_cidr = var.onprem_vpc_cidr
  admin_cidr      = var.admin_cidr
  grafana_eip_id  = module.onprem_vpc.grafana_eip_id
  agent_count     = 1
}

# ============================================================
# Account B - Dedicated VPN Gateway (strongSwan + S3 config)
# ============================================================

module "onprem_vpn" {
  source = "./modules/onprem/vpn"
  providers = {
    aws = aws.onprem
  }

  vpc_id          = module.onprem_vpc.vpc_id
  subnet_id       = module.onprem_vpc.subnet_id
  key_name        = module.onprem_k8s.key_name
  vpn_eip_id      = module.onprem_vpc.vpn_eip_id
  cloud_vpc_cidr  = var.cloud_vpc_cidr
  onprem_vpc_cidr = var.onprem_vpc_cidr
  admin_cidr      = var.admin_cidr
  region          = var.onprem_region
}

# ============================================================
# Site-to-Site VPN
# ============================================================

module "vpn" {
  source = "./modules/cross-account/vpn"
  providers = {
    aws.cloud  = aws.cloud
    aws.onprem = aws.onprem
  }

  cloud_vpn_gateway_id  = module.cloud_vpc.vpn_gateway_id
  onprem_public_ip      = module.onprem_vpc.vpn_eip
  onprem_vpc_cidr       = var.onprem_vpc_cidr
  cloud_vpc_cidr        = var.cloud_vpc_cidr
  onprem_route_table_id = module.onprem_vpc.route_table_id
  vpn_instance_eni_id   = module.onprem_vpn.vpn_instance_eni_id
  tunnel1_cidr          = var.vpn_tunnel_cidr_1
  tunnel2_cidr          = var.vpn_tunnel_cidr_2
  config_bucket         = module.onprem_vpn.config_bucket
}

# ============================================================
# Cloud k3s Agents (join on-prem control plane over VPN)
# ============================================================

module "cloud_k3s_agents" {
  source = "./modules/cloud/k3s-agents"
  providers = {
    aws = aws.cloud
    tls = tls
  }

  subnet_ids        = module.cloud_vpc.private_subnet_ids
  security_group_id = module.cloud_vpc.k3s_agents_security_group_id
  instance_type     = var.instance_type
  k3s_token         = var.k3s_token
  k3s_server_ip     = module.onprem_k8s.k3s_server_private_ip
  agent_count       = 1
}

# ============================================================
# ALB (fronts both cloud and on-prem k3s targets)
# ============================================================

module "alb" {
  source = "./modules/cloud/alb"
  providers = {
    aws = aws.cloud
  }

  vpc_id              = module.cloud_vpc.vpc_id
  public_subnet_ids   = module.cloud_vpc.public_subnet_ids
  cloud_agent_ips      = module.cloud_k3s_agents.agent_private_ips
  onprem_k3s_agent_ips = module.onprem_k8s.k3s_agent_private_ips
}

# ============================================================
# CloudFront (fronts the ALB)
# ============================================================

module "cloudfront" {
  source = "./modules/cloud/cloudfront"
  providers = {
    aws = aws.cloud
  }

  alb_dns_name = module.alb.alb_dns_name
}

# ============================================================
# CloudFront Logs (Firehose → S3 + Glue/Athena)
# ============================================================

module "cloudfront_logs" {
  source = "./modules/cloud/cloudfront-logs"
  providers = {
    aws = aws.cloud
  }

  distribution_arn = module.cloudfront.distribution_arn
  distribution_id  = module.cloudfront.distribution_id
}

# ============================================================
# CloudWatch Network Synthetic Monitor (ICMP: cloud -> on-prem)
# ============================================================

module "network_monitor" {
  source = "./modules/cloud/network-monitor"
  providers = {
    aws = aws.cloud
  }

  source_subnet_arns = module.cloud_vpc.private_subnet_arns
  onprem_agent_ip    = module.onprem_k8s.k3s_agent_private_ips[0]
}

# ============================================================
# Grafana ALB (HTTPS with self-signed cert, on-prem account)
# ============================================================

module "grafana_alb" {
  source = "./modules/onprem/grafana-alb"
  providers = {
    aws = aws.onprem
    tls = tls
  }

  vpc_id             = module.onprem_vpc.vpc_id
  vpc_cidr           = var.onprem_vpc_cidr
  cloud_vpc_cidr     = var.cloud_vpc_cidr
  subnet_ids         = module.onprem_vpc.subnet_ids
  grafana_private_ip = module.onprem_k8s.grafana_private_ip
}

# ============================================================
# Grafana Dashboards (deployed via API, decoupled from EC2)
# ============================================================

module "grafana_dashboards" {
  source = "./modules/onprem/grafana-dashboards"

  grafana_public_ip   = module.onprem_vpc.grafana_eip
  ssh_private_key     = module.onprem_k8s.ssh_private_key
  grafana_instance_id = module.onprem_k8s.grafana_instance_id

  depends_on = [module.onprem_k8s]
}

# ============================================================
# Application Deployment (kubectl apply, no EC2 replacement)
# ============================================================

module "k8s_app" {
  source = "./modules/onprem/k8s-app"

  k3s_server_public_ip = module.onprem_k8s.k3s_server_public_ip
  ssh_private_key      = module.onprem_k8s.ssh_private_key

  depends_on = [module.onprem_k8s]
}

# ============================================================
# Route 53 Health Check (traffic source for CloudFront)
# ============================================================

resource "aws_route53_health_check" "cloudfront" {
  provider = aws.cloud

  fqdn              = module.cloudfront.distribution_domain_name
  port              = 443
  type              = "HTTPS"
  resource_path     = "/"
  request_interval  = 10
  failure_threshold = 3
  enable_sni        = true

  tags = { Name = "cloudfront-health-check" }
}
