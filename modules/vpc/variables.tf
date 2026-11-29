variable "name" {
  description = "Name prefix for every resource."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.name))
    error_message = "name must be lowercase alphanumeric with hyphens, 2-31 characters, starting with a letter."
  }
}

variable "cidr" {
  description = "IPv4 CIDR of the VPC. Must be a /16 so the fixed subnet layout fits."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr, 0)) && endswith(var.cidr, "/16")
    error_message = "cidr must be a valid IPv4 CIDR with a /16 mask."
  }
}

variable "azs" {
  description = "Exactly three availability zone names."
  type        = list(string)

  validation {
    condition     = length(var.azs) == 3 && length(distinct(var.azs)) == 3
    error_message = "Provide exactly three distinct availability zones."
  }
}

variable "cluster_name" {
  description = "EKS cluster name used for subnet discovery tags. Null skips the cluster tags."
  type        = string
  default     = null
}

variable "nat_strategy" {
  description = "single: one NAT gateway. per_az: one per AZ (no cross-AZ egress). none: no NAT, private subnets have no default route."
  type        = string
  default     = "per_az"

  validation {
    condition     = contains(["single", "per_az", "none"], var.nat_strategy)
    error_message = "nat_strategy must be single, per_az or none."
  }
}

variable "enable_endpoints" {
  description = "Create the S3 gateway endpoint and the interface endpoints EKS nodes need."
  type        = bool
  default     = true
}

variable "interface_endpoints" {
  description = "Interface endpoint service short names."
  type        = list(string)
  default     = ["ecr.api", "ecr.dkr", "sts", "ec2", "logs"]
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
