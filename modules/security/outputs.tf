output "alb_sg_id" {
  value       = aws_security_group.alb.id
  description = "The ID of the ALB Security Group"
}

output "compute_sg_id" {
  value       = aws_security_group.compute.id
  description = "The ID of the Compute Security Group"
}

output "database_sg_id" {
  value       = aws_security_group.database.id
  description = "The ID of the Database Security Group"
}

output "iam_instance_profile_name" {
  value       = aws_iam_instance_profile.compute.name
  description = "The name of the IAM instance profile for compute instances"
}

output "iam_instance_profile_arn" {
  value       = aws_iam_instance_profile.compute.arn
  description = "The ARN of the IAM instance profile for compute instances"
}
