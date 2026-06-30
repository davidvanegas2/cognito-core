output "web_client_id" {
  description = "OAuth web/SPA app client ID."
  value       = aws_cognito_user_pool_client.web.id
}

output "domain_prefix" {
  description = "The Cognito domain prefix."
  value       = aws_cognito_user_pool_domain.main.domain
}

output "hosted_ui_base_url" {
  description = "Base URL of the Hosted UI / Managed Login for this pool."
  value       = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${local.aws_region}.amazoncognito.com"
}

output "authorize_endpoint" {
  description = "OAuth2 authorization endpoint (where sign-in begins)."
  value       = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${local.aws_region}.amazoncognito.com/oauth2/authorize"
}

output "token_endpoint" {
  description = "OAuth2 token endpoint (where the auth code is exchanged for tokens)."
  value       = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${local.aws_region}.amazoncognito.com/oauth2/token"
}

output "aws_region" {
  description = "Region (echoed for demo scripts)."
  value       = local.aws_region
}
