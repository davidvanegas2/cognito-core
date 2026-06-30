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
# REQUIRED for Managed Login (managed_login_version = 2): unlike the classic
# Hosted UI (v1), Managed Login renders from a branding *style* that must exist
# for the app client. Without it, the sign-in page shows "Login pages
# unavailable — Please contact an administrator." So we create one.
#
# use_cognito_provided_values = true applies Cognito's default Managed Login
# styling — zero config, enough to demo the modern UI. To customize colors/logos,
# either supply a `settings` JSON document here or use the console's no-code
# visual editor (App integration -> your client -> Managed login -> Edit).
#
# Note on provider issue #44188 (second `terraform plan` failing when a pool has
# multiple clients but only some are branded): it does NOT bite us — this is the
# pool's only branded client, so the provider's per-client refetch stays
# consistent. Only add branding for additional clients if you accept that caveat.
resource "aws_cognito_managed_login_branding" "web" {
  user_pool_id                = local.user_pool_id
  client_id                   = aws_cognito_user_pool_client.web.id
  use_cognito_provided_values = true
}
