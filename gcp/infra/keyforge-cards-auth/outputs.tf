output "clients_url" {
  description = "The console page of the OAuth clients"
  value       = "https://console.cloud.google.com/auth/clients?project=${google_project.auth.project_id}"
}
