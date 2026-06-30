output "users_table_name" {
  description = "DynamoDB table the Post Confirmation trigger provisions users into."
  value       = aws_dynamodb_table.users.name
}

output "pre_sign_up_lambda_arn" {
  description = "Pre Sign-up trigger ARN (also injected into module 01)."
  value       = aws_lambda_function.fn["pre_signup"].arn
}

output "post_confirmation_lambda_arn" {
  description = "Post Confirmation trigger ARN."
  value       = aws_lambda_function.fn["post_confirmation"].arn
}

output "pre_token_generation_lambda_arn" {
  description = "Pre Token Generation (V2) trigger ARN."
  value       = aws_lambda_function.fn["pre_token_generation"].arn
}

output "aws_region" {
  description = "Region (echoed for demo scripts)."
  value       = local.aws_region
}

output "reapply_module_01_hint" {
  description = "Reminder of the two-step wiring."
  value       = "Triggers wired via ../01-user-pool-basics/01.auto.tfvars — now run: terraform -chdir=../01-user-pool-basics apply"
}
