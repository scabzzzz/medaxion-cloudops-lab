output "site_url" {
  description = "Public HTTPS URL of the site."
  value       = "https://${module.cloudfront.domain_name}"
}

output "alb_dns_name" {
  description = "ALB DNS name. Hitting it directly returns 403 (by design)."
  value       = module.alb.alb_dns_name
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID."
  value       = module.cloudfront.distribution_id
}

output "ecr_repository_url" {
  description = "Push images here."
  value       = module.ecs.ecr_repository_url
}

output "ecs_cluster_name" {
  description = "ECS cluster."
  value       = module.ecs.cluster_name
}

output "ecs_service_name" {
  description = "ECS service."
  value       = module.ecs.service_name
}

output "docs_bucket" {
  description = "Documents bucket name."
  value       = module.docs_bucket.bucket_id
}

output "db_address" {
  description = "RDS endpoint (null when enable_database = false)."
  value       = var.enable_database ? module.db[0].address : null
}
