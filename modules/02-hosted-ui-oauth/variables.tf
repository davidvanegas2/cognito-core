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

variable "callback_urls" {
  description = "OAuth redirect URIs the Hosted UI may send the auth code back to. Defaults cover a local listener and Postman's hosted callback for quick testing."
  type        = list(string)
  default = [
    "http://localhost:8080/callback",
    "https://oauth.pstmn.io/v1/callback",
  ]
}

variable "logout_urls" {
  description = "URLs the Hosted UI may redirect to after sign-out."
  type        = list(string)
  default = [
    "http://localhost:8080/",
  ]
}

variable "domain_prefix_override" {
  description = "Optional fixed Cognito domain prefix. If null, a random suffix is appended to project_name to avoid global collisions."
  type        = string
  default     = null
}
