output "alb_arn" {
  description = "ALB ARN."
  value       = aws_lb.this.arn
}

output "alb_dns_name" {
  description = "ALB DNS name (CloudFront's origin). Direct requests return 403."
  value       = aws_lb.this.dns_name
}

output "security_group_id" {
  description = "ALB security group ID (app SG allows ingress from this)."
  value       = aws_security_group.alb.id
}

output "target_group_arn" {
  description = "Target group the ECS service registers tasks into."
  value       = aws_lb_target_group.app.arn
  # ECS rejects a target group that isn't attached to a load balancer yet;
  # this makes the service wait for the listener rule.
  depends_on = [aws_lb_listener_rule.from_cloudfront]
}
