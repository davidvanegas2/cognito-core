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

variable "allowed_email_domains" {
  description = "Email domains the Pre Sign-up trigger will accept. Anything else is rejected."
  type        = list(string)
  default     = ["example.com"]
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention for the trigger functions (keeps log storage trivially free)."
  type        = number
  default     = 7
}
