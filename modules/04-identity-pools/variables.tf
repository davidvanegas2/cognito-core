# Module 04 takes no required variables — everything it needs (the user pool id,
# client id, region) comes from module 01's remote state. This file exists so the
# module is self-documenting and easy to extend.

variable "bucket_name_override" {
  description = "Optional fixed S3 bucket name. If null, a random suffix is added to keep it globally unique."
  type        = string
  default     = null
}
