output "cluster_name" {
  description = "ECS cluster name."
  value       = aws_ecs_cluster.this.name
}

output "service_name" {
  description = "ECS service name."
  value       = aws_ecs_service.web.name
}

output "task_family" {
  description = "Task definition family."
  value       = aws_ecs_task_definition.web.family
}

output "ecr_repository_url" {
  description = "ECR repository URL to push images to."
  value       = aws_ecr_repository.web.repository_url
}

output "app_security_group_id" {
  description = "Task security group (the DB SG allows ingress from this)."
  value       = aws_security_group.app.id
}

output "log_group_name" {
  description = "CloudWatch log group for container logs."
  value       = aws_cloudwatch_log_group.web.name
}
