terraform {
  required_version = ">= 1.13.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "aws" {
  region = local.aws_region

  # Account guard: use a specific profile and/or refuse the wrong account.
  # Both null by default (no restriction). See variables.tf + the README.
  profile             = var.aws_profile
  allowed_account_ids = var.expected_account_id == null ? [] : [var.expected_account_id]

  default_tags {
    tags = {
      Project   = local.project_name
      ManagedBy = "terraform"
      Workshop  = "cognito-core"
      Module    = "03-lambda-triggers"
    }
  }
}
