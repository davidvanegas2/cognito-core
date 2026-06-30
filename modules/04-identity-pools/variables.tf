# Module 04 takes no required variables — everything it needs (the user pool id,
# client id, region) comes from module 01's remote state. This file exists so the
# module is self-documenting and easy to extend.

# --- Account guard (recommended) ------------------------------------------
# Set both (easiest via env vars: TF_VAR_expected_account_id, TF_VAR_aws_profile)
# so Terraform uses a known profile AND hard-fails if the resolved credentials
# belong to any other AWS account. Both default to null = off. See the
# top-level README, "Targeting the right account".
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

variable "bucket_name_override" {
  description = "Optional fixed S3 bucket name. If null, a random suffix is added to keep it globally unique."
  type        = string
  default     = null
}
