variable "vpc_id" {
  type        = string
  description = "The ID of the VPC"
}

variable "environment" {
  type        = string
  description = "The target environment (dev or prod)"
}

variable "private_data_subnet_ids" {
  type        = list(string)
  description = "The list of private data subnet IDs for the DB Subnet Group"
}

variable "database_sg_id" {
  type        = string
  description = "The ID of the Database Security Group"
}

variable "db_name" {
  type        = string
  description = "The name of the initial database"
  default     = "grafana"
}

variable "db_username" {
  type        = string
  description = "The database master username"
  default     = "dbadmin"
}

variable "skip_rds" {
  type        = bool
  description = "Skip deploying physical RDS instances when emulating in LocalStack Community Edition"
  default     = false
}

