output "monitor_arn" {
  value = aws_networkmonitor_monitor.hybrid.arn
}

output "probe_ids" {
  description = "Probe IDs keyed by source subnet index"
  value       = { for k, p in aws_networkmonitor_probe.to_onprem_agent : k => p.probe_id }
}
