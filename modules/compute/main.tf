# 1. Standalone Compute Instance (For Dev, or Prod under LocalStack emulation)
resource "aws_instance" "grafana" {
  count = (var.environment != "prod" || var.skip_compute_ha) ? 1 : 0

  ami                    = var.ami_id
  instance_type          = "t3.micro"
  subnet_id              = var.private_app_subnet_ids[0]
  vpc_security_group_ids = [var.compute_sg_id]
  iam_instance_profile   = var.iam_instance_profile_name

  user_data = templatefile("${path.module}/userdata.sh", {
    ssm_password_path = var.ssm_password_path
    db_endpoint       = var.db_endpoint
    db_name           = var.db_name
    db_username       = var.db_username
  })

  tags = {
    Name        = "${var.environment}-compute-instance"
    Environment = var.environment
  }
}

# 2. Application Load Balancer (ALB) - Production Only (Skipped in LocalStack)
resource "aws_lb" "main" {
  count = (var.environment == "prod" && !var.skip_compute_ha) ? 1 : 0

  name               = "${var.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.alb_sg_id]
  subnets            = var.public_subnet_ids

  tags = {
    Name        = "${var.environment}-alb"
    Environment = var.environment
  }
}

# 3. ALB Target Group - Production Only
resource "aws_lb_target_group" "tg" {
  count = (var.environment == "prod" && !var.skip_compute_ha) ? 1 : 0

  name     = "${var.environment}-tg"
  port     = 3000
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    path                = "/api/health"
    port                = "3000"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name        = "${var.environment}-tg"
    Environment = var.environment
  }
}

# 4. ALB Listener - Production Only
resource "aws_lb_listener" "http" {
  count = (var.environment == "prod" && !var.skip_compute_ha) ? 1 : 0

  load_balancer_arn = aws_lb.main[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg[0].arn
  }
}

# 5. Launch Template for Auto Scaling Group - Production Only
resource "aws_launch_template" "lt" {
  count = (var.environment == "prod" && !var.skip_compute_ha) ? 1 : 0

  name_prefix   = "${var.environment}-lt-"
  image_id      = var.ami_id
  instance_type = "t3.micro"

  iam_instance_profile {
    name = var.iam_instance_profile_name
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [var.compute_sg_id]
  }

  user_data = base64encode(templatefile("${path.module}/userdata.sh", {
    ssm_password_path = var.ssm_password_path
    db_endpoint       = var.db_endpoint
    db_name           = var.db_name
    db_username       = var.db_username
  }))

  lifecycle {
    create_before_destroy = true
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name        = "${var.environment}-asg-instance"
      Environment = var.environment
    }
  }
}

# 6. Auto Scaling Group (ASG) - Production Only
resource "aws_autoscaling_group" "asg" {
  count = (var.environment == "prod" && !var.skip_compute_ha) ? 1 : 0

  name_prefix         = "${var.environment}-asg-"
  vpc_zone_identifier = var.private_app_subnet_ids
  target_group_arns   = [aws_lb_target_group.tg[0].arn]
  min_size            = 2
  max_size            = 5
  desired_capacity    = 2

  launch_template {
    id      = aws_launch_template.lt[0].id
    version = "$Latest"
  }

  lifecycle {
    create_before_destroy = true
  }

  tag {
    key                 = "Name"
    value               = "${var.environment}-asg-instance"
    propagate_at_launch = true
  }

  tag {
    key                 = "Environment"
    value               = var.environment
    propagate_at_launch = true
  }
}
