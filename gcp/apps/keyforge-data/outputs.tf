output "bucket_name" {
  description = "Private GCS bucket for derived data"
  value       = module.cloud_run.bucket_name
}

output "database_secret_id" {
  description = "Secret Manager secret that holds the database URLs"
  value       = module.database_secret.secret_id
}
