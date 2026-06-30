###############################################################################
# Module 02 — Hosted UI / Managed Login + OAuth2 (authorization-code + PKCE)
#
# Instead of building sign-in screens (and the MFA challenge dance from module
# 01) yourself, Cognito hosts them for you. The modern (2026) version is
# "Managed Login" — a branded, no-code sign-in experience that supports
# passkeys and choice-based sign-in. Apps integrate via standard OAuth2.
###############################################################################

# Read module 01's outputs (the user pool) from its local state file.
data "terraform_remote_state" "base" {
  backend = "local"
  config = {
    path = "${path.module}/../01-user-pool-basics/terraform.tfstate"
  }
}

locals {
  user_pool_id = data.terraform_remote_state.base.outputs.user_pool_id
  aws_region   = data.terraform_remote_state.base.outputs.aws_region
  project_name = data.terraform_remote_state.base.outputs.project_name
}

# Domain prefixes are GLOBAL within a region, so add randomness unless overridden.
resource "random_id" "domain" {
  byte_length = 3
}

locals {
  # Cognito domain prefixes may NOT contain the reserved word "cognito"
  # (case-insensitive) — and our project_name is literally "cognito-core", so a
  # naive "${project_name}-..." prefix is rejected with InvalidParameterException.
  # Strip any "cognito" occurrences, collapse the resulting double hyphens, and
  # trim stray leading/trailing hyphens. "cognito-core" -> "core".
  project_slug = trim(
    replace(replace(lower(local.project_name), "cognito", ""), "--", "-"),
    "-",
  )
  # Fall back to "app" if stripping left nothing (e.g. project_name == "cognito").
  domain_base = local.project_slug != "" ? local.project_slug : "app"

  domain_prefix = coalesce(
    var.domain_prefix_override,
    "${local.domain_base}-auth-${random_id.domain.hex}",
  )
}

# ---- The Hosted UI / Managed Login domain ----------------------------------
# A Cognito-prefix domain (no custom domain -> no ACM cert, no Route 53, no
# cost). managed_login_version = 2 selects the new Managed Login experience;
# 1 would be the classic Hosted UI.
#
# ⚠️ ORPHAN RISK: this is a separate resource. `terraform destroy` removes it,
# but a leftover domain (e.g. created by hand) will block deleting the pool and
# block re-creating this lesson. There is one domain per pool.
resource "aws_cognito_user_pool_domain" "main" {
  domain                = local.domain_prefix
  user_pool_id          = local.user_pool_id
  managed_login_version = 2
}

# ---- App client: web/SPA, OAuth authorization-code flow --------------------
# Public client (no secret) so we can use PKCE — the standard for browser/SPA
# apps that can't keep a secret. allowed_oauth_flows_user_pool_client = true is
# what actually turns on the OAuth endpoints for this client.
resource "aws_cognito_user_pool_client" "web" {
  name         = "${local.project_name}-web-client"
  user_pool_id = local.user_pool_id

  generate_secret = false

  allowed_oauth_flows                  = ["code"]
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]

  callback_urls = var.callback_urls
  logout_urls   = var.logout_urls

  # ALLOW_USER_AUTH enables the modern choice-based sign-in (password / passkey
  # / one-time code) inside Managed Login. REFRESH lets the SPA refresh tokens.
  explicit_auth_flows = [
    "ALLOW_USER_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  prevent_user_existence_errors = "ENABLED"
}

# ---- Managed Login branding -------------------------------------------------
# We deliberately DON'T declare an aws_cognito_managed_login_branding resource.
# Setting managed_login_version = 2 on the domain (above) already activates
# Managed Login with Cognito's default styling — enough to demo the modern UI on
# camera with zero extra config.
#
# Why no explicit branding resource? With more than one app client in a pool
# (we have the module-01 `cli` client plus this `web` client), the provider has
# a known refetch bug that makes the SECOND `terraform plan` fail when only some
# clients have a branding resource (hashicorp/terraform-provider-aws#44188).
# Re-planning is routine in a workshop, so we avoid the trap entirely.
#
# To customize colors/logos, use the no-code visual editor in the Cognito
# console (App integration -> your client -> Managed login -> Edit), or — if you
# want it in Terraform and accept the caveat above — add:
#
#   resource "aws_cognito_managed_login_branding" "web" {
#     user_pool_id                = local.user_pool_id
#     client_id                   = aws_cognito_user_pool_client.web.id
#     use_cognito_provided_values = true   # or supply a `settings` JSON document
#   }
