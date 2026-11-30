output "distribution_id" {
  description = "CloudFront distribution ID (for cache invalidations)."
  value       = aws_cloudfront_distribution.this.id
}

output "domain_name" {
  description = "Public hostname, e.g. d1234abcd.cloudfront.net."
  value       = aws_cloudfront_distribution.this.domain_name
}
