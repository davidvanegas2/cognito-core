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
