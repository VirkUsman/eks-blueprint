output "role_arn" {
  description = "ARN of the role. Annotate the service account with eks.amazonaws.com/role-arn."
  value       = aws_iam_role.this.arn
}

output "role_name" {
  description = "Name of the role."
  value       = aws_iam_role.this.name
}

output "subjects" {
  description = "Token subjects the trust policy accepts."
  value       = local.subjects
}
