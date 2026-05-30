# --- ALB Security Group ---
resource "aws_security_group" "alb" {
  name_prefix = "hybrid-alb-"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "hybrid-alb-sg" }
}

# --- ALB ---
resource "aws_lb" "hybrid" {
  name               = "hybrid-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  tags = { Name = "hybrid-alb" }
}

# --- IP Target Group (supports both AWS and on-prem targets) ---
resource "aws_lb_target_group" "hybrid" {
  name        = "hybrid-targets"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    path                = "/"
    matcher             = "200"
  }

  tags = { Name = "hybrid-target-group" }
}

# --- Listener ---
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.hybrid.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.hybrid.arn
  }
}

# --- Register cloud k3s agent targets (local VPC) ---
resource "aws_lb_target_group_attachment" "cloud_agents" {
  count            = length(var.cloud_agent_ips)
  target_group_arn = aws_lb_target_group.hybrid.arn
  target_id        = var.cloud_agent_ips[count.index]
  port             = 30080
}

# --- Register on-prem targets (k3s worker nodes via VPN) ---
resource "aws_lb_target_group_attachment" "onprem_agents" {
  count             = length(var.onprem_k3s_agent_ips)
  target_group_arn  = aws_lb_target_group.hybrid.arn
  target_id         = var.onprem_k3s_agent_ips[count.index]
  port              = 30080
  availability_zone = "all"
}
