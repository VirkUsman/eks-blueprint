output "cluster_name" {
  description = "Cluster name."
  value       = aws_eks_cluster.this.name
}

output "cluster_arn" {
  description = "Cluster ARN."
  value       = aws_eks_cluster.this.arn
}

output "cluster_endpoint" {
  description = "API server endpoint."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64 CA bundle of the API server."
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_primary_security_group_id" {
  description = "Security group EKS attaches to the control plane and managed nodes."
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}

output "oidc_provider_arn" {
  description = "ARN of the IAM OIDC provider for IRSA."
  value       = aws_iam_openid_connect_provider.this.arn
}

output "oidc_provider_url" {
  description = "OIDC issuer without the https:// prefix, as IRSA trust policies expect."
  value       = replace(aws_eks_cluster.this.identity[0].oidc[0].issuer, "https://", "")
}

output "kms_key_arn" {
  description = "ARN of the secrets encryption key."
  value       = aws_kms_key.secrets.arn
}

output "node_role_arn" {
  description = "IAM role ARN of the system node group."
  value       = aws_iam_role.node.arn
}

output "log_group_name" {
  description = "CloudWatch log group of the control plane logs."
  value       = aws_cloudwatch_log_group.cluster.name
}

output "access_entry_keys" {
  description = "Keys of the access entries created."
  value       = keys(aws_eks_access_entry.this)
}
