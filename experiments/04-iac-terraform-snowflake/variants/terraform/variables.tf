variable "organization_name" {
  type        = string
  description = "ORG_NAME from the Day 0 bootstrap output"
}

variable "account_name" {
  type        = string
  description = "ACCOUNT_NAME from the Day 0 bootstrap output"
}

variable "user" {
  type        = string
  description = "Your Snowflake username"
}

variable "private_key_path" {
  type        = string
  description = "Path to your .p8 key, e.g. ~/.snowflake/keys/me.p8"
}

variable "warehouse_size" {
  type    = string
  default = "XSMALL"

  validation {
    condition     = contains(["XSMALL", "SMALL"], var.warehouse_size)
    error_message = "Experiment warehouses must be XSMALL or SMALL."
  }
}
