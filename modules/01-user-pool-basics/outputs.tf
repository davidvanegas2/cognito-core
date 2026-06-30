# These outputs are read by the demo scripts and by modules 02–04 via
# terraform_remote_state.

output "user_pool_id" {
  description = "Cognito User Pool ID (e.g. us-east-1_AbCdEfGhI)."
  value       = aws_cognito_user_pool.main.id
}

output "user_pool_arn" {
  description = "User Pool ARN — used as the source_arn for Lambda invoke permissions (module 03)."
  value       = aws_cognito_user_pool.main.arn
}

output "user_pool_endpoint" {
  description = "Pool endpoint host (cognito-idp.<region>.amazonaws.com/<pool id>) — the OIDC issuer / provider name."
  value       = aws_cognito_user_pool.main.endpoint
}

output "cli_client_id" {
  description = "Public app client ID used for CLI auth demos and as the Identity Pool's provider client (module 04)."
  value       = aws_cognito_user_pool_client.cli.id
}

output "aws_region" {
  description = "Region the pool lives in (echoed for downstream modules/scripts)."
  value       = var.aws_region
}

output "project_name" {
  description = "Project prefix (echoed for downstream modules)."
  value       = var.project_name
}
