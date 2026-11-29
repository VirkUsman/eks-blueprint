variable "role_name" {
  description = "Name of the IAM role."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.role_name))
    error_message = "role_name must be 1-64 characters from A-Z a-z 0-9 + = , . @ _ -"
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the cluster's IAM OIDC provider."
  type        = string

  validation {
    condition     = can(regex("^arn:[a-z-]+:iam::[0-9]{12}:oidc-provider/.+$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be an IAM OIDC provider ARN."
  }
}

variable "oidc_provider_url" {
  description = "Issuer URL of the OIDC provider, without the https:// prefix."
  type        = string

  validation {
    condition     = !startswith(var.oidc_provider_url, "https://") && length(var.oidc_provider_url) > 0
    error_message = "oidc_provider_url must not start with https://."
  }
}

variable "service_accounts" {
  description = "Service accounts allowed to assume the role, each as \"namespace:name\". Wildcards are rejected on purpose."
  type        = list(string)

  validation {
    condition     = length(var.service_accounts) > 0
    error_message = "Provide at least one service account."
  }

  validation {
    condition     = alltrue([for s in var.service_accounts : can(regex("^[a-z0-9-]+:[a-z0-9.-]+$", s))])
    error_message = "Each service account must look like \"namespace:name\" with no wildcards."
  }
}

variable "audience" {
  description = "Token audience the trust policy requires."
  type        = string
  default     = "sts.amazonaws.com"
}

variable "policy_arns" {
  description = "Managed policy ARNs to attach to the role."
  type        = map(string)
  default     = {}
}

variable "inline_policy_json" {
  description = "Optional inline policy document (JSON) attached to the role."
  type        = string
  default     = null

  validation {
    condition     = var.inline_policy_json == null || can(jsondecode(var.inline_policy_json))
    error_message = "inline_policy_json must be valid JSON."
  }
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200."
  }
}

variable "tags" {
  description = "Tags applied to the role."
  type        = map(string)
  default     = {}
}
