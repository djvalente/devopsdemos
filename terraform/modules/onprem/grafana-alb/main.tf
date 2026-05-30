# Self-signed TLS certificate
resource "tls_private_key" "grafana" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "grafana" {
  private_key_pem = tls_private_key.grafana.private_key_pem

  subject {
    common_name  = "grafana.hybrid.local"
    organization = "Hybrid Simulation"
  }

  dns_names = [
    "grafana.hybrid.local",
    "*.elb.amazonaws.com",
    "*.us-east-1.elb.amazonaws.com",
  ]

  validity_period_hours = 8760 # 1 year

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth",
  ]
}

# Import cert to ACM
resource "aws_acm_certificate" "grafana" {
  private_key      = tls_private_key.grafana.private_key_pem
  certificate_body = tls_self_signed_cert.grafana.cert_pem

  tags = { Name = "grafana-self-signed" }
}

# ALB Security Group — HTTPS from admin IP only
resource "aws_security_group" "grafana_alb" {
  name_prefix = "grafana-alb-"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr, var.cloud_vpc_cidr]
    description = "HTTPS from on-prem and cloud VPC via VPN"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "grafana-alb-sg" }
}

# ALB
resource "aws_lb" "grafana" {
  name               = "grafana-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.grafana_alb.id]
  subnets            = var.subnet_ids

  tags = { Name = "grafana-alb" }
}

# Target Group — Grafana on port 3000
resource "aws_lb_target_group" "grafana" {
  name        = "grafana-targets"
  port        = 3000
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    path                = "/api/health"
    matcher             = "200"
  }

  tags = { Name = "grafana-target-group" }
}

# Register Grafana instance
resource "aws_lb_target_group_attachment" "grafana" {
  target_group_arn = aws_lb_target_group.grafana.arn
  target_id        = var.grafana_private_ip
  port             = 3000
}

# HTTPS Listener
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.grafana.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate.grafana.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.grafana.arn
  }
}
