###############################################################################
# Module 04 — Identity Pools (federated AWS credentials)
#
# This is the payoff. A User Pool tells you WHO a user is (a JWT). An *Identity
# Pool* trades that proof of identity for real, short-lived AWS credentials via
# STS — so a client can call AWS services directly, with IAM permissions scoped
# to that specific user. No backend in the request path.
#
# We scope the authenticated role so each user can only touch their OWN prefix
# in an S3 bucket, using the IAM policy variable ${cognito-identity:sub}.
###############################################################################

data "terraform_remote_state" "base" {
  backend = "local"
  config = {
    path = "${path.module}/../01-user-pool-basics/terraform.tfstate"
  }
}

data "aws_caller_identity" "current" {}

locals {
  user_pool_id  = data.terraform_remote_state.base.outputs.user_pool_id
  cli_client_id = data.terraform_remote_state.base.outputs.cli_client_id
  aws_region    = data.terraform_remote_state.base.outputs.aws_region
  project_name  = data.terraform_remote_state.base.outputs.project_name
  provider_name = "cognito-idp.${local.aws_region}.amazonaws.com/${local.user_pool_id}"
}

resource "random_id" "bucket" {
  byte_length = 4
}

locals {
  bucket_name = coalesce(
    var.bucket_name_override,
    "${local.project_name}-idpool-${random_id.bucket.hex}",
  )
}

# ---- The Identity Pool ------------------------------------------------------
# It trusts our User Pool app client as an identity provider. No guest access
# (allow_unauthenticated_identities = false) — users must present a valid token.
resource "aws_cognito_identity_pool" "main" {
  identity_pool_name               = "${local.project_name}-identity-pool"
  allow_unauthenticated_identities = false

  cognito_identity_providers {
    client_id               = local.cli_client_id
    provider_name           = local.provider_name
    server_side_token_check = false
  }
}

# ---- The authenticated role + its trust policy ------------------------------
# THIS is the crux of Identity Pools. The role is assumed via web identity
# federation. The trust policy says: only the Cognito Identity service may
# assume me, only for THIS identity pool (aud), and only for AUTHENTICATED
# identities (amr). The amr/aud values are injected by Cognito at AssumeRole
# time, not by the caller.
data "aws_iam_policy_document" "authenticated_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = ["cognito-identity.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "cognito-identity.amazonaws.com:aud"
      values   = [aws_cognito_identity_pool.main.id]
    }

    condition {
      test     = "ForAnyValue:StringLike"
      variable = "cognito-identity.amazonaws.com:amr"
      values   = ["authenticated"]
    }
  }
}

resource "aws_iam_role" "authenticated" {
  name               = "${local.project_name}-idpool-authenticated"
  assume_role_policy = data.aws_iam_policy_document.authenticated_trust.json
}

# ---- The permissions the credentials grant ---------------------------------
# Per-user isolation: ${cognito-identity.amazonaws.com:sub} resolves to the
# caller's own identity id, so each user can only read/write objects under
# private/<their-own-sub>/*. They can also LIST the bucket, but only their own
# prefix (enforced via the s3:prefix condition).
#
# NOTE: the ${...} below are IAM policy variables, NOT Terraform — we escape
# them as $${...} so Terraform passes them through literally.
data "aws_iam_policy_document" "authenticated_s3" {
  statement {
    sid       = "ListOwnPrefixOnly"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.demo.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["private/$${cognito-identity.amazonaws.com:sub}/*"]
    }
  }

  statement {
    sid     = "ReadWriteOwnObjects"
    effect  = "Allow"
    actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = [
      "${aws_s3_bucket.demo.arn}/private/$${cognito-identity.amazonaws.com:sub}/*",
    ]
  }
}

resource "aws_iam_role_policy" "authenticated_s3" {
  name   = "scoped-s3-access"
  role   = aws_iam_role.authenticated.id
  policy = data.aws_iam_policy_document.authenticated_s3.json
}

# ---- Attach the role to the pool -------------------------------------------
resource "aws_cognito_identity_pool_roles_attachment" "main" {
  identity_pool_id = aws_cognito_identity_pool.main.id

  roles = {
    authenticated = aws_iam_role.authenticated.arn
  }
}

# ---- The demo S3 bucket -----------------------------------------------------
# force_destroy = true so `terraform destroy` empties + removes it even if the
# demo wrote objects (prevents an orphaned, non-empty bucket).
resource "aws_s3_bucket" "demo" {
  bucket        = local.bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket                  = aws_s3_bucket.demo.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
