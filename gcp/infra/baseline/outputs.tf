# Outputs for GCP Baseline stack

output "ci_service_account_email" {
  description = "CI/CD service account email"
  value       = module.ci_service_account.email
}

output "ci_service_account_id" {
  description = "CI/CD service account ID"
  value       = module.ci_service_account.id
}

output "project_id" {
  description = "GCP project ID"
  value       = local.project_id
}

output "state_bucket_name" {
  description = "Tofu state bucket name"
  value       = module.state_bucket.name
}

output "state_bucket_url" {
  description = "Tofu state bucket URL"
  value       = module.state_bucket.url
}

output "alerts_topic_id" {
  description = "The Pub/Sub topic that the budget and the alert policies publish to"
  value       = google_pubsub_topic.alerts.id
}
output "sops_kms_key" {
  description = "The Cloud KMS key that wraps the SOPS data keys (.sops.yaml)"
  value       = google_kms_crypto_key.sops.id
}
