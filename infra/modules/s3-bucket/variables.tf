variable "bucket_name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "force_destroy" {
  description = "Allow `terraform destroy` to delete the bucket even if it still holds objects. true for dev labs, false for anything real."
  type        = bool
  default     = false
}

variable "versioning_enabled" {
  description = "Keep prior object versions (protects against accidental overwrite/delete)."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key for SSE-KMS. null = SSE-S3 (AES256), which is required for ALB log buckets."
  type        = string
  default     = null
}

variable "expiration_days" {
  description = "Expire current objects after N days (null = keep forever)."
  type        = number
  default     = null
}

variable "noncurrent_version_expiration_days" {
  description = "Delete non-current (overwritten/deleted) versions after N days, so versioning doesn't grow cost forever."
  type        = number
  default     = 30
}

variable "extra_policy_json" {
  description = "Additional bucket policy statements (JSON) merged with the TLS-only deny, e.g. log-delivery grants."
  type        = string
  default     = null
}
