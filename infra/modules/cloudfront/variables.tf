variable "name" {
  description = "Name prefix, e.g. medlab-dev."
  type        = string
}

variable "origin_domain_name" {
  description = "Origin hostname (the ALB DNS name)."
  type        = string
}

variable "origin_verify_header_name" {
  description = "Custom header added to every origin request so the ALB can tell it's us."
  type        = string
  default     = "X-Origin-Verify"
}

variable "origin_verify_header_value" {
  description = "Shared secret value for the origin-verify header."
  type        = string
  sensitive   = true
}

variable "static_path_patterns" {
  description = "Paths served with edge caching (static assets). Everything else is passed through uncached."
  type        = list(string)
  default     = ["/css/*"]
}

variable "price_class" {
  description = "PriceClass_100 = North America + Europe edges only (cheapest)."
  type        = string
  default     = "PriceClass_100"
}
