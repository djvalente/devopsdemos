output "alb_dns_name" {
  value = aws_lb.grafana.dns_name
}

output "tls_certificate" {
  description = "Self-signed TLS certificate (PEM)"
  value       = tls_self_signed_cert.grafana.cert_pem
}
