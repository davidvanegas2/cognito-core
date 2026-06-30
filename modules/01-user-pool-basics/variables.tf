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
