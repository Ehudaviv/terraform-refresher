locals {
  default_egress_rules = [
    {
      description = "Allow all outbound traffic"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  alb_ingress_rules = [
    {
      description = "HTTP ingress"
      from_port   = 80
      to_port     = 80
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    },
    {
      description = "HTTPS ingress"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  compute_ingress_rules = [
    {
      description = "Grafana service ingress from ALB"
      from_port   = 3000
      to_port     = 3000
      protocol    = "tcp"
      cidr_blocks = []
      use_alb_sg  = true
    }
  ]

  database_ingress_rules = [
    {
      description = "PostgreSQL database ingress from Compute SG"
      from_port   = 5432
      to_port     = 5432
      protocol    = "tcp"
    }
  ]
}

# 1. ALB Security Group
resource "aws_security_group" "alb" {
  name        = "${var.environment}-alb-sg"
  description = "Security group for Application Load Balancer"
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = local.alb_ingress_rules
    content {
      description      = ingress.value.description
      from_port        = ingress.value.from_port
      to_port          = ingress.value.to_port
      protocol         = ingress.value.protocol
      cidr_blocks      = ingress.value.cidr_blocks
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = []
      self             = false
    }
  }

  dynamic "egress" {
    for_each = local.default_egress_rules
    content {
      description      = egress.value.description
      from_port        = egress.value.from_port
      to_port          = egress.value.to_port
      protocol         = egress.value.protocol
      cidr_blocks      = egress.value.cidr_blocks
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = []
      self             = false
    }
  }

  tags = {
    Name        = "${var.environment}-alb-sg"
    Environment = var.environment
  }
}

# 2. Compute (EC2) Security Group
resource "aws_security_group" "compute" {
  name        = "${var.environment}-compute-sg"
  description = "Security group for compute instances running Grafana"
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = local.compute_ingress_rules
    content {
      description      = ingress.value.description
      from_port        = ingress.value.from_port
      to_port          = ingress.value.to_port
      protocol         = ingress.value.protocol
      cidr_blocks      = ingress.value.cidr_blocks
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = ingress.value.use_alb_sg ? [aws_security_group.alb.id] : []
      self             = false
    }
  }

  dynamic "egress" {
    for_each = local.default_egress_rules
    content {
      description      = egress.value.description
      from_port        = egress.value.from_port
      to_port          = egress.value.to_port
      protocol         = egress.value.protocol
      cidr_blocks      = egress.value.cidr_blocks
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = []
      self             = false
    }
  }

  tags = {
    Name        = "${var.environment}-compute-sg"
    Environment = var.environment
  }
}

# 3. Database (RDS) Security Group
resource "aws_security_group" "database" {
  name        = "${var.environment}-database-sg"
  description = "Security group for database instance"
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = local.database_ingress_rules
    content {
      description      = ingress.value.description
      from_port        = ingress.value.from_port
      to_port          = ingress.value.to_port
      protocol         = ingress.value.protocol
      cidr_blocks      = []
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = [aws_security_group.compute.id]
      self             = false
    }
  }

  dynamic "egress" {
    for_each = local.default_egress_rules
    content {
      description      = egress.value.description
      from_port        = egress.value.from_port
      to_port          = egress.value.to_port
      protocol         = egress.value.protocol
      cidr_blocks      = egress.value.cidr_blocks
      ipv6_cidr_blocks = []
      prefix_list_ids  = []
      security_groups  = []
      self             = false
    }
  }

  tags = {
    Name        = "${var.environment}-database-sg"
    Environment = var.environment
  }
}

# 4. Least-Privilege IAM Configurations
resource "aws_iam_role" "compute" {
  name = "${var.environment}-compute-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.environment}-compute-role"
    Environment = var.environment
  }
}

resource "aws_iam_policy" "ssm_read" {
  name        = "${var.environment}-ssm-read-policy"
  description = "Policy to allow reading database password from SSM Parameter Store namespace"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters"
        ]
        Resource = "arn:aws:ssm:us-east-1:*:parameter/${var.environment}/database/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ssm_attach" {
  role       = aws_iam_role.compute.name
  policy_arn = aws_iam_policy.ssm_read.arn
}

resource "aws_iam_instance_profile" "compute" {
  name = "${var.environment}-compute-profile"
  role = aws_iam_role.compute.name

  tags = {
    Name        = "${var.environment}-compute-profile"
    Environment = var.environment
  }
}
