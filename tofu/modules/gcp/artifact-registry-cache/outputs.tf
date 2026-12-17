output "location" {
  description = "Region of the repository"
  value       = google_artifact_registry_repository.main.location
}

output "name" {
  description = "Name of the repository"
  value       = google_artifact_registry_repository.main.name
}

output "repository_id" {
  description = "ID of the repository, the last part of its URL"
  value       = google_artifact_registry_repository.main.repository_id
}
