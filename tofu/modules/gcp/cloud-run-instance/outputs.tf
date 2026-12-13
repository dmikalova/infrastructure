output "instance_name" {
  description = "Cloud Run instance name"
  value       = google_cloud_run_v2_instance.app.name
}

output "service_account_email" {
  description = "Service account that the instance runs as"
  value       = local.service_account_email
}
