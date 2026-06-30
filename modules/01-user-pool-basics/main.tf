###############################################################################
# Module 01 — User Pool Basics
#
# A Cognito *User Pool* is a managed user directory + OIDC identity provider:
# it stores users, runs sign-up/sign-in, and issues JWTs (ID / access / refresh
# tokens). An *app client* is how an application talks to the pool. This module
# creates one pool and one PUBLIC app client suited to CLI demos, plus optional
# wiring points for the Lambda triggers added in module 03.
###############################################################################

locals {
  # Attach a lambda_config block only if module 03 has injected at least one ARN.
  triggers_enabled = (
    var.pre_sign_up_lambda_arn != null ||
    var.post_confirmation_lambda_arn != null ||
    var.pre_token_generation_lambda_arn != null
  )
}

resource "aws_cognito_user_pool" "main" {
  name = "${var.project_name}-pool"

  # ---- Feature tier --------------------------------------------------------
  # ESSENTIALS is the modern (2026) default and unlocks choice-based auth,
  # passkeys, email OTP, and Managed Login — while keeping the 10,000 free
  # MAU/month allowance. We never use PLUS (threat protection): it has no free
  # tier and bills per user.
  user_pool_tier = "ESSENTIALS"

  # ---- How users identify themselves --------------------------------------
  # Sign in with email (alias). Cognito auto-verifies the email attribute.
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  # Recover the account via a verified email (no SMS -> no SNS charges).
  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  # ---- Password policy (available on every tier) ---------------------------
  password_policy {
    minimum_length                   = 12
    require_uppercase                = true
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
  }

  # ---- MFA: TOTP (software token) ------------------------------------------
  # OPTIONAL = users may enroll TOTP but aren't forced to (keeps demos simple;
  # the lesson shows enrollment explicitly). TOTP is free; we deliberately do
  # NOT enable SMS MFA, which would bill through SNS.
  mfa_configuration = "OPTIONAL"
  software_token_mfa_configuration {
    enabled = true
  }

  # ---- Email delivery ------------------------------------------------------
  # COGNITO_DEFAULT is the built-in sender: free, but throttled (~50/day) and
  # for testing only. Production would point this at Amazon SES (billed). Our
  # demos use admin-confirm, so no verification email is actually required.
  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  # A standard attribute we rely on later (module 03 reads the email domain).
  schema {
    name                     = "email"
    attribute_data_type      = "String"
    required                 = true
    mutable                  = true
    developer_only_attribute = false
    string_attribute_constraints {
      min_length = 1
      max_length = 256
    }
  }

  # ---- Lambda triggers (wired by module 03; absent until then) -------------
  dynamic "lambda_config" {
    for_each = local.triggers_enabled ? [1] : []
    content {
      pre_sign_up       = var.pre_sign_up_lambda_arn
      post_confirmation = var.post_confirmation_lambda_arn

      # Pre token generation uses the V2 trigger so the Lambda can customize
      # the ACCESS token (not just the ID token, as V1 allowed).
      dynamic "pre_token_generation_config" {
        for_each = var.pre_token_generation_lambda_arn != null ? [1] : []
        content {
          lambda_arn     = var.pre_token_generation_lambda_arn
          lambda_version = "V2_0"
        }
      }
    }
  }

  # Deleting test pools should be frictionless in a workshop.
  deletion_protection = "INACTIVE"
}

# ---- App client: PUBLIC, for CLI demos -------------------------------------
# No client secret (`generate_secret = false`) so CLI/SDK calls don't need a
# SECRET_HASH — far easier to demonstrate on camera. A server-side
# "confidential" client (with a secret) is discussed in the README.
resource "aws_cognito_user_pool_client" "cli" {
  name         = "${var.project_name}-cli-client"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret = false

  # USER_PASSWORD_AUTH is the simplest flow to drive from the CLI (send
  # username+password, get tokens). SRP is the production-grade browser/SDK
  # default (password never leaves the client); we allow it too. REFRESH_TOKEN
  # is always needed to mint fresh tokens without re-prompting.
  #
  # NOTE the ALLOW_* names — the bare legacy names (USER_PASSWORD_AUTH,
  # ADMIN_NO_SRP_AUTH, CUSTOM_AUTH_FLOW_ONLY) are deprecated and can't be mixed.
  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  # Token lifetimes. Short access/ID tokens, longer refresh — typical defaults.
  id_token_validity      = 60
  access_token_validity  = 60
  refresh_token_validity = 30
  token_validity_units {
    id_token      = "minutes"
    access_token  = "minutes"
    refresh_token = "days"
  }

  # Don't reveal whether a username exists on failed auth (avoids enumeration).
  prevent_user_existence_errors = "ENABLED"
}
