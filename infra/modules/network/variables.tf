variable "name" {
  description = "Name prefix for all resources, e.g. medlab-dev."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to span. 2 is the minimum for an ALB and for RDS subnet groups."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "single_nat_gateway" {
  description = "true = one shared NAT (~$33/mo, but an AZ outage cuts egress for all AZs). false = one NAT per AZ (HA, cost x AZs)."
  type        = bool
  default     = true
}

variable "enable_flow_logs" {
  description = "Send VPC Flow Logs to CloudWatch Logs."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  description = "CloudWatch retention for flow logs."
  type        = number
  default     = 14
}
