# Hybrid Cloud Simulation: AWS + On-Prem (Simulated)

A Terraform project that builds a hybrid cloud environment across two AWS accounts — one acting as "cloud" and the other simulating an on-premises data center. A single k3s cluster spans both environments over a Site-to-Site VPN, with full observability powered by Prometheus, Loki, and Grafana.

## Architecture

```
Account A (Cloud)                              Account B (Simulated On-Prem)
┌────────────────────────────────┐  S2S VPN   ┌────────────────────────────────┐
│  CloudFront                    │            │                                │
│    └─► ALB (HTTP)              │◄──────────►│  VPN Gateway (strongSwan EC2)  │
│          ├─ Cloud k3s agents ──┼────join────┼─► k3s Control Plane (EC2)      │
│          └─ On-prem targets ───┼────────────┼─► k3s Worker (EC2)             │
│                                │            │                                │
│  EC2 (k3s agents)              │            │  Grafana ALB (internal HTTPS,  │
│  NAT Gateway                   │            │    self-signed cert)           │
│  VPN Gateway (AWS VGW)         │            │    └─► Grafana (EC2)           │
│  CloudWatch Network Monitor    │            │                                │
│  CloudFront Logs (Firehose →   │            │  Prometheus (NodePort 30090)   │
│    S3 → Glue/Athena)           │            │  Loki (NodePort 30100)         │
│                                │            │                                │
│  VPC: 10.0.0.0/16              │            │  VPC: 10.1.0.0/16              │
└────────────────────────────────┘            └────────────────────────────────┘
                                              
Single k3s cluster spanning both environments.
Control plane lives on-prem; workers in both locations.
Dedicated strongSwan EC2 handles the VPN tunnel on the on-prem side.
ALB routes to all workers via IP target group (NodePort 30080).
CloudFront sits in front of the ALB with additional CloudWatch metrics enabled.
Grafana reads Prometheus and Loki from the k3s server via NodePort.
Nodes are labeled with topology.kubernetes.io/zone (cloud / onprem) for scheduling.
CloudWatch Network Monitor sends ICMP probes from cloud subnets to on-prem.
```

## What Gets Deployed

- **k3s cluster** — control plane on-prem, agents in both accounts, joined over VPN
- **Site-to-Site VPN** — AWS VPN Gateway (cloud) ↔ strongSwan EC2 (on-prem), config delivered via S3
- **Flask demo app** — simple Python web app deployed as a k8s Deployment + NodePort Service (port 30080)
- **ALB** — public Application Load Balancer with IP target group spanning cloud and on-prem workers
- **CloudFront** — distribution in front of the ALB with additional CloudWatch metrics
- **CloudFront access logs** — Firehose delivery stream → S3, with Glue catalog + Athena table for querying
- **CloudWatch Network Monitor** — ICMP synthetic probes from cloud private subnets to on-prem agent
- **Prometheus** — kube-prometheus-stack via Helm, exposed on NodePort 30090
- **Loki + Promtail** — log aggregation via Helm, Loki exposed on NodePort 30100
- **Grafana** — standalone EC2 instance with Prometheus and Loki datasources auto-provisioned
- **Grafana dashboards** — community dashboards (Kubernetes Cluster #15760, Node Exporter Full #1860) deployed via API
- **Grafana service account** — `aws-devops-agent` Viewer account with API token for programmatic access

## Module Structure

Modules are organized by account ownership:

```
modules/
  cloud/                    # Resources in Account A (aws.cloud provider)
    vpc/                    # VPC with public/private subnets, NAT gateway, VPN gateway
    k3s-agents/             # k3s agent nodes (join on-prem control plane over VPN)
    alb/                    # Application Load Balancer fronting all k3s workers
    cloudfront/             # CloudFront distribution in front of the ALB
    cloudfront-logs/        # Firehose → S3, Glue catalog + Athena table for CF access logs
    network-monitor/        # CloudWatch Network Monitor (ICMP probes: cloud → on-prem)
  onprem/                   # Resources in Account B (aws.onprem provider)
    vpc/                    # VPC with EIPs for VPN and Grafana
    k8s/                    # k3s control plane, worker node, Grafana EC2, security groups
    vpn/                    # strongSwan VPN gateway EC2 + S3/IAM for config delivery
    grafana-alb/            # Internal HTTPS ALB for Grafana with self-signed TLS cert
    grafana-dashboards/     # Community dashboard import + Grafana service account (via API)
    k8s-app/                # Flask demo app deployment via SSH + kubectl apply
  cross-account/            # Resources spanning both accounts
    vpn/                    # AWS Site-to-Site VPN connection, routing, strongSwan config upload
```

## Prerequisites

- Two AWS accounts with CLI profiles configured (default names: `cloud` and `onprem`)
- Terraform >= 1.5
- AWS provider ~> 5.0
- TLS provider ~> 4.0
- Grafana provider ~> 3.25

## Usage

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars  # edit with your values
terraform init
terraform apply
```

## Configuration

| Variable | Description | Default |
|---|---|---|
| `cloud_profile` | AWS CLI profile for the cloud account | `cloud` |
| `onprem_profile` | AWS CLI profile for the simulated on-prem account | `onprem` |
| `cloud_region` | AWS region for the cloud account | `us-east-1` |
| `onprem_region` | AWS region for the on-prem account | `us-east-1` |
| `cloud_vpc_cidr` | CIDR block for the cloud VPC | `10.0.0.0/16` |
| `onprem_vpc_cidr` | CIDR block for the on-prem VPC | `10.1.0.0/16` |
| `instance_type` | EC2 instance type for k8s nodes | `t3.small` |
| `k3s_token` | Shared token for k3s cluster join | — (change me) |
| `admin_cidr` | Your public IP CIDR for SSH/Grafana access | — |
| `vpn_tunnel_cidr_1` | CIDR for VPN tunnel 1 | `169.254.10.0/30` |
| `vpn_tunnel_cidr_2` | CIDR for VPN tunnel 2 | `169.254.10.4/30` |

Generate a secure k3s token:

```bash
openssl rand -hex 32
```

## SSH Access

Terraform generates SSH key pairs and stores them in state. Extract them before connecting:

```bash
# On-prem instances (k3s server, agent, Grafana, VPN gateway)
terraform output -raw onprem_ssh_key > /tmp/onprem-key.pem
chmod 600 /tmp/onprem-key.pem

# Cloud agent instances
terraform output -raw cloud_ssh_key > /tmp/cloud-key.pem
chmod 600 /tmp/cloud-key.pem
```

Connect:

```bash
# k3s control plane
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw k3s_server_public_ip)

# VPN instance
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw vpn_instance_public_ip)
```

## Verify

```bash
# CloudFront endpoint
curl -k https://$(terraform output -raw cloudfront_domain_name)

# ALB direct
curl http://$(terraform output -raw alb_dns_name)

# Grafana (admin / admin)
open "$(terraform output -raw grafana_url)"

# All k3s nodes (expect: 1 server + 1 on-prem agent + cloud agents)
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw k3s_server_public_ip) \
  kubectl get nodes -o wide

# VPN tunnel status
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw vpn_instance_public_ip) \
  sudo ipsec status

# Prometheus targets
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw k3s_server_public_ip) \
  'curl -s http://localhost:30090/api/v1/targets | python3 -c "import sys,json; t=json.load(sys.stdin)[\"data\"][\"activeTargets\"]; print(f\"{len(t)} active targets\")"'

# Loki readiness
ssh -i /tmp/onprem-key.pem ubuntu@$(terraform output -raw k3s_server_public_ip) \
  curl -s http://localhost:30100/ready

# Grafana service account token (for programmatic API access)
terraform output -raw grafana_aws_devops_agent_token
```

## Outputs

| Output | Description |
|---|---|
| `alb_dns_name` | ALB DNS name (fronts cloud and on-prem targets) |
| `cloudfront_domain_name` | CloudFront distribution URL |
| `cloudfront_distribution_id` | CloudFront distribution ID (for DevOps Agent CloudWatch Alarm) |
| `grafana_url` | Grafana URL via ALB (HTTPS, self-signed) |
| `grafana_direct_url` | Grafana direct URL (HTTP :3000) |
| `grafana_alb_tls_cert` | Grafana ALB self-signed TLS certificate (PEM) |
| `k3s_server_public_ip` | On-prem k3s control plane public IP |
| `vpn_instance_public_ip` | On-prem VPN gateway public IP |
| `onprem_ssh_key` | SSH private key for on-prem instances (sensitive) |
| `cloud_ssh_key` | SSH private key for cloud instances (sensitive) |
| `cf_logs_s3_bucket` | S3 bucket storing CloudFront access logs |
| `cf_logs_glue_database` | Glue database for Athena queries on CloudFront logs |
| `cf_logs_glue_table` | Glue table for Athena queries on CloudFront logs |
| `grafana_aws_devops_agent_token` | Grafana service account token for programmatic access (sensitive) |
| `cloud_vpc_id` | Cloud VPC ID (for DevOps Agent private connection) |
| `cloud_subnet_ids` | Cloud private subnet IDs, comma-separated (for DevOps Agent private connection) |
| `athena_workgroup_name` | Athena workgroup for CloudFront log queries |

## Teardown

```bash
# Destroy Grafana-managed resources first (provider needs the instance alive)
terraform destroy -target=module.grafana_dashboards

# Then destroy everything else
terraform destroy
```
