variable "cluster_name" {
  description = "EKS cluster name."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-_]{0,99}$", var.cluster_name))
    error_message = "cluster_name must start with a letter and use only letters, digits, hyphens and underscores (max 100)."
  }
}

variable "kubernetes_version" {
  description = "Kubernetes minor version, for example 1.31."
  type        = string
  default     = "1.31"

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "kubernetes_version must look like 1.31."
  }
}

variable "vpc_id" {
  description = "VPC the cluster runs in."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for nodes and the cluster's worker-facing ENIs."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "EKS needs subnets in at least two availability zones."
  }
}

variable "control_plane_subnet_ids" {
  description = "Optional dedicated subnets (for example the intra tier) for the control plane ENIs. Defaults to subnet_ids."
  type        = list(string)
  default     = null
}

variable "endpoint_private_access" {
  description = "Enable the private API endpoint."
  type        = bool
  default     = true
}

variable "endpoint_public_access" {
  description = "Enable the public API endpoint. Leave false to make the API reachable only from inside the VPC."
  type        = bool
  default     = false
}

variable "public_access_cidrs" {
  description = "CIDRs allowed on the public endpoint when it is enabled."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.public_access_cidrs : can(cidrnetmask(c))])
    error_message = "public_access_cidrs must all be valid IPv4 CIDRs."
  }
}

variable "enabled_log_types" {
  description = "Control plane log types to ship to CloudWatch."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  validation {
    condition     = alltrue([for t in var.enabled_log_types : contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], t)])
    error_message = "enabled_log_types may only contain api, audit, authenticator, controllerManager, scheduler."
  }
}

variable "log_retention_days" {
  description = "Retention of the control plane log group."
  type        = number
  default     = 90

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days must be a value CloudWatch Logs accepts."
  }
}

variable "kms_key_deletion_window_days" {
  description = "Deletion window of the secrets encryption key."
  type        = number
  default     = 30

  validation {
    condition     = var.kms_key_deletion_window_days >= 7 && var.kms_key_deletion_window_days <= 30
    error_message = "kms_key_deletion_window_days must be between 7 and 30."
  }
}

variable "system_node_group" {
  description = "Managed node group for system pods (CoreDNS, Karpenter). Everything else is expected to run on Karpenter nodes."
  type = object({
    instance_types = optional(list(string), ["m6i.large"])
    min_size       = optional(number, 2)
    max_size       = optional(number, 3)
    desired_size   = optional(number, 2)
    ami_type       = optional(string, "AL2023_x86_64_STANDARD")
    disk_size      = optional(number, 50)
  })
  default = {}

  validation {
    condition     = var.system_node_group.min_size <= var.system_node_group.desired_size && var.system_node_group.desired_size <= var.system_node_group.max_size
    error_message = "system_node_group needs min_size <= desired_size <= max_size."
  }

  validation {
    condition     = var.system_node_group.min_size >= 2
    error_message = "Keep at least two system nodes so CoreDNS and Karpenter survive a node loss."
  }
}

variable "addons" {
  description = "Managed add-ons to install. Versions are left to EKS defaults unless set."
  type = map(object({
    version = optional(string)
  }))
  default = {
    "vpc-cni"                = {}
    "coredns"                = {}
    "kube-proxy"             = {}
    "eks-pod-identity-agent" = {}
  }
}

variable "access_entries" {
  description = "Cluster access entries keyed by a friendly name. Policy examples: AmazonEKSClusterAdminPolicy, AmazonEKSViewPolicy."
  type = map(object({
    principal_arn     = string
    policy_arn        = string
    access_scope_type = optional(string, "cluster")
    namespaces        = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for e in values(var.access_entries) : contains(["cluster", "namespace"], e.access_scope_type)])
    error_message = "access_scope_type must be cluster or namespace."
  }

  validation {
    condition     = alltrue([for e in values(var.access_entries) : e.access_scope_type == "cluster" || length(e.namespaces) > 0])
    error_message = "Namespace-scoped access entries need at least one namespace."
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
