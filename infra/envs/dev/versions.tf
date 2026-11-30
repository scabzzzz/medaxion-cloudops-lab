terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  # Partial backend config: bucket and region are passed at init time
  # (-backend-config=...), so the same code works for any account.
  # use_lockfile = S3-native state locking (Terraform >= 1.10): a .tflock
  # object prevents two applies at once - no DynamoDB table needed anymore.
  backend "s3" {
    key          = "dev/terraform.tfstate"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.region

  # Stamped on every resource that supports tags: cost allocation, ownership
  # and "who made this?" answered for free.
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Repository  = var.repository
    }
  }
}
