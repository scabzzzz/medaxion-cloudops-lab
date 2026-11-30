variable "name" {
  description = "Name prefix, e.g. medlab-dev."
  type        = string
}

variable "vpc_id" {
  description = "VPC for the DB security group."
  type        = string
}

variable "data_subnet_ids" {
  description = "Isolated data-tier subnets (no internet route)."
  type        = list(string)
}

variable "app_security_group_id" {
  description = "Only this SG (the ECS tasks) may connect on 3306."
  type        = string
}

variable "db_name" {
  description = "Initial database (schema) name."
  type        = string
  default     = "healthportal"
}

variable "master_username" {
  description = "Master user. The password is generated and stored in Secrets Manager by RDS itself."
  type        = string
  default     = "dbadmin"
}

variable "engine_version" {
  description = "MySQL major.minor. RDS picks the latest patch and auto-upgrades minors."
  type        = string
  default     = "8.4"
}

variable "parameter_group_family" {
  description = "Parameter group family matching engine_version."
  type        = string
  default     = "mysql8.4"
}

variable "instance_class" {
  description = "Instance size. t4g = Graviton burstable, the cheapest option."
  type        = string
  default     = "db.t4g.micro"
}

variable "allocated_storage" {
  description = "Initial storage in GiB."
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Storage autoscaling ceiling in GiB."
  type        = number
  default     = 100
}

variable "multi_az" {
  description = "Synchronous standby in a 2nd AZ (automatic failover). Doubles cost; on for prod."
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Block deletion. false in dev so destroy works; true for prod."
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Skip the snapshot on delete. true in dev; false for prod."
  type        = bool
  default     = true
}

variable "backup_retention_days" {
  description = "Automated backup / point-in-time-recovery window."
  type        = number
  default     = 7
}
