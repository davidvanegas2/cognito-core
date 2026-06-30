###############################################################################
# Module 03 — Lambda Triggers
#
# Cognito triggers are synchronous hooks into the auth lifecycle. This module
# builds three of the most useful ones and wires them onto the module-01 pool:
#
#   • Pre Sign-up        — gatekeep by email domain + auto-confirm
#   • Post Confirmation  — auto-provision a user record in DynamoDB
#   • Pre Token Gen (V2) — inject custom claims into ID *and* access tokens
#
# Wiring note: the user pool is owned by module 01's state. Rather than split
# pool ownership, this module exports the three Lambda ARNs to a generated
# tfvars file in module 01, which you then re-apply. See this module's README,
# and the `local_file.inject_into_module_01` resource below.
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
  user_pool_arn = data.terraform_remote_state.base.outputs.user_pool_arn
  aws_region    = data.terraform_remote_state.base.outputs.aws_region
  project_name  = data.terraform_remote_state.base.outputs.project_name

  # Map of the three trigger functions -> their source directory + env vars.
  functions = {
    pre_signup = {
      source_dir = "${path.module}/src/pre_signup"
      env        = { ALLOWED_EMAIL_DOMAINS = join(",", var.allowed_email_domains) }
    }
    post_confirmation = {
      source_dir = "${path.module}/src/post_confirmation"
      env        = { USERS_TABLE = aws_dynamodb_table.users.name }
    }
    pre_token_generation = {
      source_dir = "${path.module}/src/pre_token_generation"
      env        = {}
    }
  }
}

# ---- DynamoDB table the Post Confirmation trigger writes to -----------------
# PAY_PER_REQUEST (on-demand): no provisioned capacity, so nothing bills while
# idle. A handful of items is well within the free tier.
resource "aws_dynamodb_table" "users" {
  name         = "${local.project_name}-users"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "sub"

  attribute {
    name = "sub"
    type = "S"
  }
}

# ---- Package each function (folder -> zip) ---------------------------------
data "archive_file" "fn" {
  for_each    = local.functions
  type        = "zip"
  source_dir  = each.value.source_dir
  output_path = "${path.module}/build/${each.key}.zip"
}

# ---- Per-function execution role -------------------------------------------
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fn" {
  for_each           = local.functions
  name               = "${local.project_name}-trigger-${replace(each.key, "_", "-")}"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Basic execution (CloudWatch Logs) for all three.
resource "aws_iam_role_policy_attachment" "basic" {
  for_each   = local.functions
  role       = aws_iam_role.fn[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Only the post-confirmation function may write to the users table (least privilege).
data "aws_iam_policy_document" "post_confirmation_ddb" {
  statement {
    actions   = ["dynamodb:PutItem"]
    resources = [aws_dynamodb_table.users.arn]
  }
}

resource "aws_iam_role_policy" "post_confirmation_ddb" {
  name   = "write-users-table"
  role   = aws_iam_role.fn["post_confirmation"].id
  policy = data.aws_iam_policy_document.post_confirmation_ddb.json
}

# ---- The Lambda functions ---------------------------------------------------
resource "aws_lambda_function" "fn" {
  for_each = local.functions

  function_name    = "${local.project_name}-${replace(each.key, "_", "-")}"
  role             = aws_iam_role.fn[each.key].arn
  runtime          = "python3.13"
  handler          = "index.handler"
  filename         = data.archive_file.fn[each.key].output_path
  source_code_hash = data.archive_file.fn[each.key].output_base64sha256
  timeout          = 5

  dynamic "environment" {
    for_each = length(each.value.env) > 0 ? [each.value.env] : []
    content {
      variables = environment.value
    }
  }
}

# Explicit log groups with short retention (avoids unbounded, though tiny, cost).
resource "aws_cloudwatch_log_group" "fn" {
  for_each          = local.functions
  name              = "/aws/lambda/${aws_lambda_function.fn[each.key].function_name}"
  retention_in_days = var.log_retention_days
}

# ---- Allow Cognito to invoke each function ---------------------------------
# Resource-based permission: principal is the Cognito service, scoped to THIS
# user pool's ARN so no other pool can invoke these functions.
resource "aws_lambda_permission" "cognito" {
  for_each      = local.functions
  statement_id  = "AllowCognitoInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.fn[each.key].function_name
  principal     = "cognito-idp.amazonaws.com"
  source_arn    = local.user_pool_arn
}

# ---- Wire the triggers into module 01 --------------------------------------
# We can't attach the triggers from here (module 01 owns the pool). Instead we
# write the ARNs into module 01's auto-loaded tfvars; you then re-apply 01. This
# keeps a single owner for the pool and is an honest demonstration of composing
# Terraform configurations. The file is git-ignored and removed on destroy.
resource "local_file" "inject_into_module_01" {
  filename = "${path.module}/../01-user-pool-basics/01.auto.tfvars"
  content  = <<-EOT
    # GENERATED by module 03 (terraform apply). Do not edit by hand.
    # Re-apply module 01 after this file changes to (de)attach the triggers.
    pre_sign_up_lambda_arn          = "${aws_lambda_function.fn["pre_signup"].arn}"
    post_confirmation_lambda_arn    = "${aws_lambda_function.fn["post_confirmation"].arn}"
    pre_token_generation_lambda_arn = "${aws_lambda_function.fn["pre_token_generation"].arn}"
  EOT
}
