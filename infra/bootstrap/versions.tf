terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Deliberately LOCAL state: this stack creates the remote-state bucket, so it
  # can't store its state there (chicken-and-egg). It's small, rarely changes
  # and can be re-imported if lost. terraform.tfstate is git-ignored.
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "medlab"
      Component = "bootstrap"
      ManagedBy = "terraform"
      Repo      = var.github_repo
    }
  }
}
