output "domain_urls" {
  description = "Custom domain URLs"
  value       = [for h in local.hosts : "https://${h}.${local.domain}"]
}

output "service_url" {
  description = "Cloud Run service URL"
  value       = module.cloud_run.service_url
}
