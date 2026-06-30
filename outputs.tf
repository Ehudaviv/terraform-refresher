output "vpc_id" {
  value       = module.vpc.vpc_id
  description = "The ID of the VPC"
}

output "public_subnet_ids" {
  value       = module.vpc.public_subnet_ids
  description = "List of IDs of public subnets"
}

output "private_app_subnet_ids" {
  value       = module.vpc.private_app_subnet_ids
  description = "List of IDs of private application subnets"
}

output "private_data_subnet_ids" {
  value       = module.vpc.private_data_subnet_ids
  description = "List of IDs of private data subnets"
}
