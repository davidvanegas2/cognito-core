output "identity_pool_id" {
  description = "Cognito Identity Pool ID (the 'aud' the authenticated role trusts)."
  value       = aws_cognito_identity_pool.main.id
}

output "authenticated_role_arn" {
  description = "IAM role users assume via web-identity federation."
  value       = aws_iam_role.authenticated.arn
}

output "demo_bucket" {
  description = "S3 bucket the scoped credentials can access (own prefix only)."
  value       = aws_s3_bucket.demo.bucket
}

output "provider_name" {
  description = "The user pool provider name used as the 'logins' key when exchanging a token."
  value       = local.provider_name
}

output "aws_region" {
  description = "Region (echoed for demo scripts)."
  value       = local.aws_region
}
