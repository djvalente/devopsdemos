output "alb_dns_name" {
  description = "ALB DNS name (fronts both cloud and on-prem targets)"
  value       = module.alb.alb_dns_name
}

output "grafana_url" {
  description = "Grafana URL via ALB (admin/admin)"
  value       = "https://${module.grafana_alb.alb_dns_name}"
}

output "grafana_direct_url" {
  description = "Grafana direct URL (admin/admin)"
  value       = "http://${module.onprem_vpc.grafana_eip}:3000"
}

output "k3s_server_public_ip" {
  description = "On-prem k3s control plane public IP (for kubectl access)"
  value       = module.onprem_k8s.k3s_server_public_ip
}

output "vpn_instance_public_ip" {
  description = "On-prem VPN gateway public IP (EIP)"
  value       = module.onprem_vpc.vpn_eip
}

output "onprem_ssh_key" {
  description = "SSH private key for on-prem instances (k8s + VPN)"
  value       = module.onprem_k8s.ssh_private_key
  sensitive   = true
}

output "cloud_ssh_key" {
  description = "SSH private key for cloud agent instances"
  value       = module.cloud_k3s_agents.ssh_private_key
  sensitive   = true
}

output "cloudfront_domain_name" {
  description = "CloudFront distribution URL"
  value       = module.cloudfront.distribution_domain_name
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID (for DevOps Agent CloudWatch Alarm)"
  value       = module.cloudfront.distribution_id
}

output "grafana_alb_tls_cert" {
  description = "Grafana ALB self-signed TLS certificate (PEM)"
  value       = module.grafana_alb.tls_certificate
}

output "cf_logs_s3_bucket" {
  description = "S3 bucket storing CloudFront access logs"
  value       = module.cloudfront_logs.s3_bucket_name
}

output "cf_logs_glue_database" {
  description = "Glue database for Athena queries on CloudFront logs"
  value       = module.cloudfront_logs.glue_database_name
}

output "cf_logs_glue_table" {
  description = "Glue table for Athena queries on CloudFront logs"
  value       = module.cloudfront_logs.glue_table_name
}

output "grafana_aws_devops_agent_token" {
  description = "Grafana service account token for aws-devops-agent (use `terraform output -raw grafana_aws_devops_agent_token`)"
  value       = module.grafana_dashboards.aws_devops_agent_token
  sensitive   = true
}

output "cloud_vpc_id" {
  description = "Cloud VPC ID (for DevOps Agent private connection)"
  value       = module.cloud_vpc.vpc_id
}

output "cloud_subnet_ids" {
  description = "Cloud private subnet IDs (comma-separated, for DevOps Agent private connection)"
  value       = join(",", module.cloud_vpc.private_subnet_ids)
}

output "athena_workgroup_name" {
  description = "Athena workgroup for CloudFront log queries (enforces output location)"
  value       = module.cloudfront_logs.athena_workgroup_name
}
