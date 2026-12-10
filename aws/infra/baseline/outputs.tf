output "tofu_ci_role_arn" {
  description = "The role that the AWS stacks assume"
  value       = aws_iam_role.tofu_ci.arn
}
