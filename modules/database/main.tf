# 1. Secret Generation (24-character master password)
resource "random_password" "db_password" {
  length           = 24
  special          = true
  # Override specials to exclude character sets that could break URI connections or JSON strings
  override_special = "_!#%^&*"
}

# 2. SSM Parameter Store Secrets Lifecycle
resource "aws_ssm_parameter" "db_password" {
  name        = "/${var.environment}/database/password"
  description = "The database master password"
  type        = "SecureString"
  value       = random_password.db_password.result

  tags = {
    Name        = "${var.environment}-db-password-parameter"
    Environment = var.environment
  }
}

# 3. RDS DB Subnet Group
resource "aws_db_subnet_group" "db" {
  count       = var.skip_rds ? 0 : 1
  name        = "${var.environment}-db-subnet-group"
  subnet_ids  = var.private_data_subnet_ids
  description = "Database subnet group for private data tier"

  tags = {
    Name        = "${var.environment}-db-subnet-group"
    Environment = var.environment
  }
}

# 4. Dev Database Instance (Single-AZ, prevent_destroy = false)
resource "aws_db_instance" "dev" {
  count = (var.environment != "prod" && !var.skip_rds) ? 1 : 0

  identifier             = "${var.environment}-db"
  allocated_storage      = 20
  max_allocated_storage  = 100
  db_name                = var.db_name
  engine                 = "postgres"
  engine_version         = "15.4"
  instance_class         = "db.t3.micro"
  username               = var.db_username
  password               = random_password.db_password.result
  db_subnet_group_name   = aws_db_subnet_group.db[0].name
  vpc_security_group_ids = [var.database_sg_id]
  multi_az               = false
  skip_final_snapshot    = true

  tags = {
    Name        = "${var.environment}-dev-db"
    Environment = var.environment
  }
}

# 5. Production Database Instance (Multi-AZ, prevent_destroy = true)
resource "aws_db_instance" "prod" {
  count = (var.environment == "prod" && !var.skip_rds) ? 1 : 0

  identifier                  = "${var.environment}-db"
  allocated_storage           = 50
  max_allocated_storage       = 500
  db_name                     = var.db_name
  engine                      = "postgres"
  engine_version              = "15.4"
  instance_class              = "db.t3.small"
  username                    = var.db_username
  password                    = random_password.db_password.result
  db_subnet_group_name        = aws_db_subnet_group.db[0].name
  vpc_security_group_ids      = [var.database_sg_id]
  multi_az                    = true
  skip_final_snapshot         = false
  final_snapshot_identifier   = "${var.environment}-db-final-snapshot"
  deletion_protection         = true # RDS native deletion protection

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name        = "${var.environment}-prod-db"
    Environment = var.environment
  }
}
