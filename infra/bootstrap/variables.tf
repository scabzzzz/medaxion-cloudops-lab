variable "region" {
  description = "AWS region for the state bucket."
  type        = string
  default     = "us-east-1"
}

variable "github_repo" {
  description = "GitHub repo as owner/name (used for tags; trust uses github_oidc_subject_prefix)."
  type        = string
  default     = "scabzzzz/medaxion-cloudops-lab"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repo))
    error_message = "github_repo must look like owner/name."
  }
}

variable "github_oidc_subject_prefix" {
  description = "Prefix of the OIDC `sub` claim GitHub issues for this repo. New repos use the IMMUTABLE form repo:OWNER@OWNER_ID/REPO@REPO_ID, which survives renames and blocks repo-resurrection attacks. Get it with: gh api repos/OWNER/REPO/actions/oidc/customization/sub --jq .sub_claim_prefix"
  type        = string
  default     = "repo:scabzzzz@46572742/medaxion-cloudops-lab@1477221515"

  validation {
    condition     = startswith(var.github_oidc_subject_prefix, "repo:")
    error_message = "Must start with repo:."
  }
}

variable "deploy_environment" {
  description = "GitHub Environment whose jobs may assume the deploy role."
  type        = string
  default     = "dev"
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set false if the account already has one (only one per URL is allowed)."
  type        = bool
  default     = true
}
