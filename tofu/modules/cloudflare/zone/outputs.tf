output "ds_record" {
  description = "DS record for the registrar, once DNSSEC is active"
  value = {
    algorithm   = cloudflare_zone_dnssec.main.algorithm
    digest      = cloudflare_zone_dnssec.main.digest
    digest_type = cloudflare_zone_dnssec.main.digest_type
    key_tag     = cloudflare_zone_dnssec.main.key_tag
  }
}

output "name_servers" {
  description = "Nameservers to set at the registrar"
  value       = cloudflare_zone.main.name_servers
}

output "zone_id" {
  description = "Zone ID"
  value       = cloudflare_zone.main.id
}
