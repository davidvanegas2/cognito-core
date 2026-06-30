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
