variable "environment_type" {
  type        = string
  description = "The deployment environment type (development or production)"

  validation {
    condition     = contains(["development", "production"], var.environment_type)
    error_message = "The environment_type variable must be set to either 'development' or 'production'."
  }
}

variable "vpc_cidr" {
  type        = string
  description = "The CIDR block for the VPC"
  default     = "10.0.0.0/16"
}

variable "subnet_config" {
  type = map(object({
    cidr_block        = string
    availability_zone = string
    type              = string
  }))
  description = "Map of subnet configurations"
  default = {
    public_1 = {
      cidr_block        = "10.0.1.0/24"
      availability_zone = "us-east-1a"
      type              = "public"
    }
    public_2 = {
      cidr_block        = "10.0.2.0/24"
      availability_zone = "us-east-1b"
      type              = "public"
    }
    private_app_1 = {
      cidr_block        = "10.0.3.0/24"
      availability_zone = "us-east-1a"
      type              = "private_app"
    }
    private_app_2 = {
      cidr_block        = "10.0.4.0/24"
      availability_zone = "us-east-1b"
      type              = "private_app"
    }
    private_data_1 = {
      cidr_block        = "10.0.5.0/24"
      availability_zone = "us-east-1a"
      type              = "private_data"
    }
    private_data_2 = {
      cidr_block        = "10.0.6.0/24"
      availability_zone = "us-east-1b"
      type              = "private_data"
    }
  }
}

variable "skip_rds" {
  type        = bool
  description = "Skip deploying physical RDS instances when emulating in LocalStack Community Edition"
  default     = true
}

variable "skip_compute_ha" {
  type        = bool
  description = "Skip deploying ASG and ALB (high availability compute) to avoid 501 errors in LocalStack Community Edition"
  default     = true
}


