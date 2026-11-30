variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project name; prefix for resource names."
  type        = string
  default     = "medlab"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "repository" {
  description = "GitHub repo that owns this infrastructure (for the Repository tag)."
  type        = string
  default     = "scabzzzz/medaxion-cloudops-lab"
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
  default     = "10.0.0.0/16"
}

variable "single_nat_gateway" {
  description = "One shared NAT (cheap) vs one per AZ (HA)."
  type        = bool
  default     = true
}

variable "enable_database" {
  description = "Create RDS MySQL (~$0.50/day). The app runs fine without it; the Providers page says the DB is disabled."
  type        = bool
  default     = false
}

variable "image_tag" {
  description = "Image tag for the initial task definition. Push this tag once by hand; afterwards the app pipeline deploys git-SHA tags."
  type        = string
  default     = "initial"
}
