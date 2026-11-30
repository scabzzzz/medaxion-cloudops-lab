variable "name" {
  description = "Name prefix, e.g. medlab-dev. The ALB is named <name>-alb."
  type        = string
}

variable "vpc_id" {
  description = "VPC to place the ALB and target group in."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR; the ALB may only send traffic to targets inside it."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets (one per AZ) for the ALB nodes."
  type        = list(string)
}

variable "target_port" {
  description = "Port the containers listen on."
  type        = number
  default     = 8080
}

variable "health_check_path" {
  description = "Liveness endpoint. Must NOT depend on downstream services such as the DB."
  type        = string
  default     = "/health"
}

variable "origin_verify_header_name" {
  description = "Custom header CloudFront adds to every origin request."
  type        = string
  default     = "X-Origin-Verify"
}

variable "origin_verify_header_value" {
  description = "Shared secret value of the origin-verify header. Requests without it get a 403."
  type        = string
  sensitive   = true
}

variable "access_logs_bucket" {
  description = "S3 bucket for ALB access logs (must use SSE-S3, not KMS)."
  type        = string
}

variable "access_logs_prefix" {
  description = "Key prefix for access logs inside the bucket."
  type        = string
  default     = "alb"
}

variable "deletion_protection" {
  description = "Prevent the ALB from being deleted. false in dev so destroy works."
  type        = bool
  default     = false
}
