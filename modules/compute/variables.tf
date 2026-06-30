variable "vpc_id" {
  type        = string
  description = "The ID of the VPC"
}

variable "environment" {
  type        = string
  description = "The target environment (dev or prod)"
}

variable "public_subnet_ids" {
  type        = list(string)
  description = "The list of public subnet IDs"
}

variable "private_app_subnet_ids" {
  type        = list(string)
  description = "The list of private application subnet IDs"
}

variable "compute_sg_id" {
  type        = string
  description = "The ID of the Compute Security Group"
}

variable "alb_sg_id" {
  type        = string
  description = "The ID of the ALB Security Group"
}

variable "iam_instance_profile_name" {
  type        = string
  description = "The name of the IAM instance profile for compute instances"
}

variable "db_endpoint" {
  type        = string
  description = "The database connection endpoint"
}

variable "db_name" {
  type        = string
  description = "The database name"
}

variable "db_username" {
  type        = string
  description = "The database master username"
}

variable "ssm_password_path" {
  type        = string
  description = "The SSM Parameter Store path containing the database password"
}

variable "skip_compute_ha" {
  type        = bool
  description = "Skip deploying ASG and ALB (high availability compute) to avoid 501 errors in LocalStack Community Edition"
  default     = false
}

variable "ami_id" {
  type        = string
  description = "The AMI ID to use for the EC2 instances"
  # Defaulting to a standard Ubuntu 22.04 LTS AMI in us-east-1 (though LocalStack will mock it)
  default     = "ami-0fc5d935ebf8bc3bc"
}
