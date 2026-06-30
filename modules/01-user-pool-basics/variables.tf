variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for resource names and tags."
  type        = string
  default     = "cognito-core"
}

# --- Account guard (recommended) ------------------------------------------
# Set both (easiest via env vars: TF_VAR_expected_account_id, TF_VAR_aws_profile)
# so Terraform uses a known profile AND hard-fails if the resolved credentials
# belong to any other AWS account. Both default to null = off (repo stays
# clone-and-go). See the top-level README, "Targeting the right account".
variable "expected_account_id" {
  description = "If set, Terraform refuses to plan/apply unless the active credentials resolve to this 12-digit account ID."
  type        = string
  default     = null
}

variable "aws_profile" {
  description = "If set, the AWS provider uses this named profile (e.g. an SSO profile) instead of the ambient credential chain."
  type        = string
  default     = null
}

# --- Lambda trigger wiring (populated by module 03) -----------------------
# These default to null, so module 01 stands alone with no triggers attached.
# Module 03 generates `01.auto.tfvars` with these ARNs and you re-apply module
# 01 to wire the triggers in. See modules/03-lambda-triggers/README.md.
variable "pre_sign_up_lambda_arn" {
  description = "ARN of the Pre Sign-up Lambda trigger (set by module 03). Null = no trigger."
  type        = string
  default     = null
}

variable "post_confirmation_lambda_arn" {
  description = "ARN of the Post Confirmation Lambda trigger (set by module 03). Null = no trigger."
  type        = string
  default     = null
}

variable "pre_token_generation_lambda_arn" {
  description = "ARN of the Pre Token Generation Lambda trigger (set by module 03). Null = no trigger."
  type        = string
  default     = null
}
