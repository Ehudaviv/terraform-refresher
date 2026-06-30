terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "5.45.0"
    }
  }
}

provider "aws" {
  region                      = "us-east-1"
  access_key                  = "mock_key"
  secret_key                  = "mock_secret"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3                   = "http://localhost:4566"
    dynamodb             = "http://localhost:4566"
    ec2                  = "http://localhost:4566"
    rds                  = "http://localhost:4566"
    iam                  = "http://localhost:4566"
    ssm                  = "http://localhost:4566"
    autoscaling          = "http://localhost:4566"
    elasticloadbalancing = "http://localhost:4566"
  }
}

locals {
  env = var.environment_type == "development" ? "dev" : "prod"
}

module "vpc" {
  source = "./modules/vpc"

  vpc_cidr      = var.vpc_cidr
  environment   = local.env
  subnet_config = var.subnet_config
}

module "security" {
  source = "./modules/security"

  vpc_id      = module.vpc.vpc_id
  environment = local.env
}

module "database" {
  source = "./modules/database"

  vpc_id                  = module.vpc.vpc_id
  environment             = local.env
  private_data_subnet_ids = module.vpc.private_data_subnet_ids
  database_sg_id          = module.security.database_sg_id
  skip_rds                = var.skip_rds
}

module "compute" {
  source = "./modules/compute"

  vpc_id                    = module.vpc.vpc_id
  environment               = local.env
  public_subnet_ids         = module.vpc.public_subnet_ids
  private_app_subnet_ids    = module.vpc.private_app_subnet_ids
  compute_sg_id             = module.security.compute_sg_id
  alb_sg_id                 = module.security.alb_sg_id
  iam_instance_profile_name = module.security.iam_instance_profile_name
  db_endpoint               = module.database.db_endpoint
  db_name                   = module.database.db_name
  db_username               = module.database.db_username
  ssm_password_path         = module.database.ssm_password_path
  skip_compute_ha           = var.skip_compute_ha
}



