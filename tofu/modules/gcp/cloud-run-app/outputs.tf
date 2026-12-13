output "bucket_name" {
  description = "GCS bucket name for app storage"
  value       = local.bucket_name
}

output "public_bucket_name" {
  description = "Public GCS bucket name, or null when public_bucket_enabled is false"
  value       = var.public_bucket_enabled ? google_storage_bucket.public[0].name : null
}

output "public_bucket_url" {
  description = "Base URL of the public bucket's objects, or null when public_bucket_enabled is false"
  value       = var.public_bucket_enabled ? "https://storage.googleapis.com/${google_storage_bucket.public[0].name}" : null
}

output "service_account_email" {
  description = "Cloud Run service account email"
  value       = local.service_account_email
}

output "service_name" {
  description = "Cloud Run service name"
  value       = google_cloud_run_v2_service.app.name
}

output "service_url" {
  description = "Cloud Run service URL"
  value       = google_cloud_run_v2_service.app.uri
}

output "config_secret_id" {
  description = "Secret Manager secret ID of the app config, or null when the app has no secrets"
  value       = length(var.secrets) > 0 ? google_secret_manager_secret.app_config[0].secret_id : null
}

output "config_secret_version" {
  description = "Version of the app config secret, or null when the app has no secrets"
  # The version number inherits secret_data's sensitivity, but is not secret.
  value = length(var.secrets) > 0 ? nonsensitive(google_secret_manager_secret_version.app_config[0].version) : null
}
