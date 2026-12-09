output "service_url" {
  description = "Cloud Run service URL"
  value       = module.cloud_run.service_url
}

output "render_url" {
  description = "Cloud Run URL of the private render service"
  value       = module.render.service_url
}
