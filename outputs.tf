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

output "alb_sg_id" {
  value       = module.security.alb_sg_id
  description = "The ID of the ALB Security Group"
}

output "compute_sg_id" {
  value       = module.security.compute_sg_id
  description = "The ID of the Compute Security Group"
}

output "database_sg_id" {
  value       = module.security.database_sg_id
  description = "The ID of the Database Security Group"
}

output "iam_instance_profile_name" {
  value       = module.security.iam_instance_profile_name
  description = "The name of the IAM instance profile for compute instances"
}

output "db_endpoint" {
  value       = module.database.db_endpoint
  description = "The database connection endpoint"
}

output "ssm_password_path" {
  value       = module.database.ssm_password_path
  description = "The SSM parameter path containing the database password"
}

output "alb_dns_name" {
  value       = module.compute.alb_dns_name
  description = "The DNS name of the Application Load Balancer"
}

output "grafana_url" {
  value       = module.compute.grafana_url
  description = "The URL to access the Grafana service"
}



