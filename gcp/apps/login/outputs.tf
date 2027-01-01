output "domain_urls" {
  description = "Custom domain URLs"
  value = concat(
    [for h in local.hosts : "https://${h}.${local.domain}"],
    [for h in local.mklv_hosts : "https://${h}.${local.mklv_domain}"],
  )
}

output "service_url" {
  description = "Cloud Run service URL"
  value       = module.cloud_run.service_url
}
