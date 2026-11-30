output "alerts_push_service_account_email" {
  description = "The account whose OIDC token kestrel accepts on /api/alert"
  value       = google_service_account.alerts_push.email
}

output "notification_channel_id" {
  description = "The Monitoring channel that posts to Discord through kestrel"
  value       = google_monitoring_notification_channel.alerts_topic.id
}
