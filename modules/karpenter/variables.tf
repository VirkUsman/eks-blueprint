variable "cluster_name" {
  description = "EKS cluster name."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-_]{0,99}$", var.cluster_name))
    error_message = "cluster_name must start with a letter and use only letters, digits, hyphens and underscores."
  }
}

variable "cluster_security_group_id" {
  description = "Security group Karpenter nodes should use (normally the EKS cluster primary security group)."
  type        = string
}

variable "auth_mode" {
  description = "How the controller gets AWS credentials: irsa or pod_identity."
  type        = string
  default     = "pod_identity"

  validation {
    condition     = contains(["irsa", "pod_identity"], var.auth_mode)
    error_message = "auth_mode must be irsa or pod_identity."
  }
}

variable "oidc_provider_arn" {
  description = "IAM OIDC provider ARN. Required when auth_mode is irsa."
  type        = string
  default     = null
}

variable "oidc_provider_url" {
  description = "OIDC issuer without https://. Required when auth_mode is irsa."
  type        = string
  default     = null
}

variable "namespace" {
  description = "Namespace the Karpenter controller runs in."
  type        = string
  default     = "kube-system"
}

variable "service_account" {
  description = "Service account of the Karpenter controller."
  type        = string
  default     = "karpenter"
}

variable "queue_name" {
  description = "Name of the SQS interruption queue. Defaults to the cluster name."
  type        = string
  default     = null
}

variable "node_role_additional_policy_arns" {
  description = "Extra managed policies for the Karpenter node role."
  type        = map(string)
  default     = {}
}

variable "nodepool" {
  description = "Values rendered into the example NodePool manifest."
  type = object({
    name                = optional(string, "default")
    instance_categories = optional(list(string), ["c", "m", "r"])
    instance_min_gen    = optional(number, 5)
    capacity_types      = optional(list(string), ["spot", "on-demand"])
    architectures       = optional(list(string), ["amd64"])
    cpu_limit           = optional(number, 200)
    consolidate_after   = optional(string, "1m")
    expire_after        = optional(string, "720h")
  })
  default = {}

  validation {
    condition     = alltrue([for c in var.nodepool.capacity_types : contains(["spot", "on-demand"], c)])
    error_message = "capacity_types may only contain spot and on-demand."
  }

  validation {
    condition     = var.nodepool.cpu_limit > 0
    error_message = "cpu_limit must be positive."
  }
}

variable "ami_alias" {
  description = "EC2NodeClass AMI alias, for example al2023@latest. Pin a version in production."
  type        = string
  default     = "al2023@latest"

  validation {
    condition     = can(regex("^(al2023|al2|bottlerocket)@(latest|v[0-9.]+)$", var.ami_alias))
    error_message = "ami_alias must look like al2023@latest or bottlerocket@v1.26.2."
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
