output "db_endpoint" {
  value       = var.skip_rds ? "localhost:5432" : one(concat(aws_db_instance.prod[*].endpoint, aws_db_instance.dev[*].endpoint))
  description = "The database connection endpoint"
}

output "db_address" {
  value       = var.skip_rds ? "localhost" : one(concat(aws_db_instance.prod[*].address, aws_db_instance.dev[*].address))
  description = "The database connection address"
}

output "db_port" {
  value       = var.skip_rds ? 5432 : one(concat(aws_db_instance.prod[*].port, aws_db_instance.dev[*].port))
  description = "The database connection port"
}

output "db_name" {
  value       = var.db_name
  description = "The name of the database"
}

output "db_username" {
  value       = var.db_username
  description = "The database master username"
}

output "ssm_password_path" {
  value       = aws_ssm_parameter.db_password.name
  description = "The SSM parameter path containing the database password"
}
