output "domain_urls" {
  description = "Custom domain URLs"
  value       = concat([for h in local.hosts : "https://${h}.${local.domain}"], ["https://${local.mklv_host}"])
}

output "service_url" {
  description = "Cloud Run service URL"
  value       = module.cloud_run.service_url
}
