variable "vpc_cidr" {
  type        = string
  description = "The CIDR block for the VPC"
}

variable "environment" {
  type        = string
  description = "The target environment (dev or prod)"
}

variable "subnet_config" {
  type = map(object({
    cidr_block        = string
    availability_zone = string
    type              = string # "public", "private_app", or "private_data"
  }))
  description = "Configuration map for all subnets"
}
