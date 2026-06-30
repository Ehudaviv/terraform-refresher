output "alb_dns_name" {
  value       = one(aws_lb.main[*].dns_name)
  description = "The DNS name of the Application Load Balancer"
}

output "instance_private_ips" {
  value       = aws_instance.grafana[*].private_ip
  description = "The private IPs of standalone compute instances"
}

output "grafana_url" {
  value       = (var.environment == "prod" && !var.skip_compute_ha) ? "http://${one(aws_lb.main[*].dns_name)}" : "http://${one(aws_instance.grafana[*].private_ip)}:3000"
  description = "The URL to access the Grafana service"
}
