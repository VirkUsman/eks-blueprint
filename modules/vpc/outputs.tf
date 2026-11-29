output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet IDs, one per AZ."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnet IDs for nodes and pods, one per AZ."
  value       = aws_subnet.private[*].id
}

output "intra_subnet_ids" {
  description = "Intra subnet IDs (no internet route), for the EKS control plane ENIs."
  value       = aws_subnet.intra[*].id
}

output "private_route_table_ids" {
  description = "Private route table IDs, one per AZ."
  value       = aws_route_table.private[*].id
}

output "nat_gateway_ids" {
  description = "NAT gateway IDs. Empty when nat_strategy is none."
  value       = aws_nat_gateway.this[*].id
}
