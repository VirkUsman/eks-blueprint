variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Cluster name, also used as the VPC name."
  type        = string
  default     = "blueprint"
}

variable "nat_strategy" {
  description = "single for dev, per_az for production."
  type        = string
  default     = "single"
}

variable "admin_role_arns" {
  description = "IAM role ARNs that get cluster admin through access entries."
  type        = list(string)
  default     = []
}

variable "karpenter_auth_mode" {
  description = "irsa or pod_identity."
  type        = string
  default     = "pod_identity"
}
