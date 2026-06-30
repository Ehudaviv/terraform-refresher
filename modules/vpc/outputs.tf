output "vpc_id" {
  value       = aws_vpc.main.id
  description = "The ID of the VPC"
}

output "public_subnet_ids" {
  value       = [for s in local.public_subnets : s.id]
  description = "List of IDs of public subnets"
}

output "private_app_subnet_ids" {
  value       = [for s in local.private_app_subnets : s.id]
  description = "List of IDs of private application subnets"
}

output "private_data_subnet_ids" {
  value       = [for s in local.private_data_subnets : s.id]
  description = "List of IDs of private data subnets"
}
