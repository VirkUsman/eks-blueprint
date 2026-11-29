output "controller_role_arn" {
  description = "IAM role ARN of the Karpenter controller."
  value       = var.auth_mode == "irsa" ? module.irsa[0].role_arn : aws_iam_role.pod_identity[0].arn
}

output "node_role_name" {
  description = "Name of the node role Karpenter hands to EC2NodeClass.spec.role."
  value       = aws_iam_role.node.name
}

output "node_role_arn" {
  description = "ARN of the node role."
  value       = aws_iam_role.node.arn
}

output "queue_name" {
  description = "Interruption queue name, passed to the Helm chart as settings.interruptionQueue."
  value       = aws_sqs_queue.interruption.name
}

output "queue_arn" {
  description = "Interruption queue ARN."
  value       = aws_sqs_queue.interruption.arn
}

output "nodepool_manifest" {
  description = "Example NodePool YAML. Apply it after the Karpenter chart is installed."
  value       = local.nodepool_manifest
}

output "ec2nodeclass_manifest" {
  description = "Example EC2NodeClass YAML."
  value       = local.ec2nodeclass_manifest
}
