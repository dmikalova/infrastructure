output "dkim_status" {
  description = "The DKIM status of mail.keyforge.cards"
  value       = aws_sesv2_email_identity.mail.dkim_signing_attributes[0].status
}

output "mklv_dkim_status" {
  description = "The DKIM status of mail.mklv.tech"
  value       = aws_sesv2_email_identity.mklv.dkim_signing_attributes[0].status
}

output "events_topic_arn" {
  description = "The SNS topic of the SES bounce and complaint events"
  value       = aws_sns_topic.events.arn
}

output "from_address" {
  description = "The sender address that the login key may use"
  value       = local.from_address
}

output "role_arn" {
  description = "The role that the login service assumes to send"
  value       = aws_iam_role.login.arn
}

output "inbox_bucket" {
  description = "The bucket of the full support email"
  value       = aws_s3_bucket.inbox.id
}

output "inbox_topic_arn" {
  description = "The SNS topic of the support inbox"
  value       = aws_sns_topic.inbox.arn
}
