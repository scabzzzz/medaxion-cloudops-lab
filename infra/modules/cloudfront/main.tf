# CloudFront in front of the ALB gives us, with no custom domain:
#   - HTTPS for viewers on the free *.cloudfront.net certificate
#   - AWS edge network + Shield Standard (L3/L4 DDoS protection) included
#   - edge caching for static assets; dynamic pages pass straight through
#   - one place to attach WAF later
# Free tier: 1 TB transfer + 10M requests per month.

# AWS-managed policies, looked up by name (no hard-coded IDs).
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

# Forwards all viewer headers/cookies/query strings plus CloudFront-* headers
# (e.g. CloudFront-Viewer-Country) - the dynamic app needs cookies for
# antiforgery tokens.
data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewerAndCloudFrontHeaders-2022-06"
}

locals {
  origin_id = "alb"
}

resource "aws_cloudfront_distribution" "this" {
  enabled         = true
  comment         = "${var.name} web"
  price_class     = var.price_class
  http_version    = "http2and3"
  is_ipv6_enabled = true

  origin {
    origin_id   = local.origin_id
    domain_name = var.origin_domain_name

    # The ALB only proves we're CloudFront if this header matches.
    custom_header {
      name  = var.origin_verify_header_name
      value = var.origin_verify_header_value
    }

    custom_origin_config {
      http_port  = 80
      https_port = 443
      # CloudFront -> ALB over HTTP because the ALB has no certificate (no
      # domain). This hop rides the AWS network, but it is unencrypted:
      # production = ACM cert on the ALB + "https-only".
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Dynamic pages: never cached, everything forwarded.
  default_cache_behavior {
    target_origin_id         = local.origin_id
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
    compress                 = true
  }

  # Static assets: cached at the edge. The app appends ?v=<hash> to these
  # URLs (asp-append-version), so a new deploy busts the cache automatically.
  dynamic "ordered_cache_behavior" {
    for_each = var.static_path_patterns
    content {
      path_pattern           = ordered_cache_behavior.value
      target_origin_id       = local.origin_id
      viewer_protocol_policy = "redirect-to-https"
      allowed_methods        = ["GET", "HEAD"]
      cached_methods         = ["GET", "HEAD"]
      cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
      compress               = true
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
