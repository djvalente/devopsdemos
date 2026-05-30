output "dashboards_deployed" {
  description = "Hash of deployed dashboard content"
  value       = null_resource.dashboards.triggers.content_hash
}

output "aws_devops_agent_token" {
  description = "Grafana service account token for aws-devops-agent (one-time visible at creation)"
  value       = grafana_service_account_token.aws_devops_agent.key
  sensitive   = true
}

output "aws_devops_agent_service_account_id" {
  description = "Numeric ID of the aws-devops-agent service account in Grafana"
  value       = grafana_service_account.aws_devops_agent.id
}
