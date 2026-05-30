resource "aws_cloudfront_distribution" "hybrid" {
  enabled         = true
  comment         = "Hybrid workload distribution"
  is_ipv6_enabled = true

  origin {
    domain_name = var.alb_dns_name
    origin_id   = "hybrid-alb"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "hybrid-alb"
    viewer_protocol_policy = "allow-all"

    forwarded_values {
      query_string = true
      headers      = ["Host", "Origin"]

      cookies {
        forward = "all"
      }
    }

    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = { Name = "hybrid-cloudfront" }
}

# Enable additional CloudWatch metrics for the distribution:
# - 4xxErrorRate broken down by status (401/403/404/...)
# - 5xxErrorRate broken down by status (502/503/504)
# - OriginLatency
# - CacheHitRate
# These are on top of the free default metrics (Requests, BytesDownloaded,
# BytesUploaded, TotalErrorRate, 4xxErrorRate, 5xxErrorRate).
# Cost: ~$0.30 per metric per month (~8 metrics = ~$2.40/mo).
resource "aws_cloudfront_monitoring_subscription" "hybrid" {
  distribution_id = aws_cloudfront_distribution.hybrid.id

  monitoring_subscription {
    realtime_metrics_subscription_config {
      realtime_metrics_subscription_status = "Enabled"
    }
  }
}
