# CloudWatch Network Synthetic Monitor
# ICMP probes from each cloud VPC subnet to the on-prem k8s agent.

resource "aws_networkmonitor_monitor" "hybrid" {
  monitor_name       = "hybrid-vpn-monitor"
  aggregation_period = 30

  tags = { Name = "hybrid-vpn-monitor" }
}

resource "aws_networkmonitor_probe" "to_onprem_agent" {
  for_each = {
    for idx, arn in var.source_subnet_arns : idx => arn
  }

  monitor_name = aws_networkmonitor_monitor.hybrid.monitor_name
  destination  = var.onprem_agent_ip
  protocol     = "ICMP"
  source_arn   = each.value
  packet_size  = 56

  tags = { Name = "cloud-to-onprem-agent-${each.key}" }
}
