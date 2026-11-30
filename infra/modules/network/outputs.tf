output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet IDs (ALB)."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnet IDs (ECS tasks)."
  value       = aws_subnet.private[*].id
  # Consumers (ECS) must not start tasks before egress works, or image pulls
  # fail. depends_on on an output makes that ordering explicit.
  depends_on = [aws_route.private_nat, aws_route_table_association.private]
}

output "data_subnet_ids" {
  description = "Isolated data subnet IDs (RDS)."
  value       = aws_subnet.data[*].id
}
