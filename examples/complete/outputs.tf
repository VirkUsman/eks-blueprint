output "cluster_name" {
  description = "Cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "API server endpoint (private by default)."
  value       = module.eks.cluster_endpoint
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.vpc.private_subnet_ids
}

output "karpenter_controller_role_arn" {
  description = "Role for the Karpenter chart's service account."
  value       = module.karpenter.controller_role_arn
}

output "karpenter_interruption_queue" {
  description = "Value for settings.interruptionQueue in the Karpenter chart."
  value       = module.karpenter.queue_name
}

output "external_dns_role_arn" {
  description = "Annotate the external-dns service account with this."
  value       = module.external_dns_irsa.role_arn
}

output "nodepool_manifest" {
  description = "Example NodePool."
  value       = module.karpenter.nodepool_manifest
}

output "ec2nodeclass_manifest" {
  description = "Example EC2NodeClass."
  value       = module.karpenter.ec2nodeclass_manifest
}
