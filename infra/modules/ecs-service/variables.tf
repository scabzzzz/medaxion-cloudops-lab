variable "name" {
  description = "Name prefix, e.g. medlab-dev. Cluster = <name>, service/family = <name>-web, ECR = <name>/web."
  type        = string
}

variable "vpc_id" {
  description = "VPC for the task security group."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets for the tasks (no public IPs)."
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "Only this SG may reach the containers."
  type        = string
}

variable "target_group_arn" {
  description = "ALB target group the service registers task IPs into."
  type        = string
}

variable "container_name" {
  description = "Container name inside the task definition (the app pipeline renders against it)."
  type        = string
  default     = "web"
}

variable "container_port" {
  description = "Port the app listens on."
  type        = number
  default     = 8080
}

variable "image_tag" {
  description = "Image tag for the Terraform-managed task definition. After the first deploy, the app pipeline owns the image (see lifecycle ignore_changes)."
  type        = string
  default     = "initial"
}

variable "cpu" {
  description = "Task CPU units (256 = 0.25 vCPU)."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Task memory in MiB."
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Initial task count; autoscaling owns it afterwards."
  type        = number
  default     = 2
}

variable "min_count" {
  description = "Autoscaling minimum. 2 = one task per AZ."
  type        = number
  default     = 2
}

variable "max_count" {
  description = "Autoscaling maximum."
  type        = number
  default     = 4
}

variable "cpu_target_percent" {
  description = "Target-tracking CPU utilization."
  type        = number
  default     = 60
}

variable "environment" {
  description = "Plain environment variables for the container."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Env var name => Secrets Manager valueFrom (e.g. <arn>:password::). Injected at task start; never stored in the task definition."
  type        = map(string)
  default     = {}
}

variable "secret_arns" {
  description = "Secret ARNs the execution role may read to resolve `secrets`."
  type        = list(string)
  default     = []
}

variable "docs_bucket_arn" {
  description = "S3 bucket the app may read/write under (task role)."
  type        = string
}

variable "dataprotection_ssm_prefix" {
  description = "SSM path for the shared ASP.NET Data Protection key ring, e.g. /medlab-dev/dataprotection."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch retention for container logs."
  type        = number
  default     = 30
}

variable "container_insights" {
  description = "ECS Container Insights: \"enabled\", \"enhanced\" or \"disabled\". Adds per-task CPU/memory/network metrics (small CloudWatch cost)."
  type        = string
  default     = "enabled"
}

variable "health_check_grace_period_seconds" {
  description = "Seconds to ignore ALB health checks after a task starts (app warm-up)."
  type        = number
  default     = 30
}
