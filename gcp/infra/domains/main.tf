# Cloud DNS Managed Zones
#
# Creates a Cloud DNS zone for each managed domain using the cloud-dns-zone module.
# Domain verification TXT records are added for Google Cloud Run domain mapping.

locals {
  domains = [
    "cddc39.tech",
    "dmikalova.dev",
    "keyforge.cards",
    "mklv.tech",
  ]
  gcp_secrets = provider::sops::file("${local.repo_root}/secrets/gcp.sops.json").data

  # Map domain to SOPS key for Google verification tokens
  verification_tokens = {
    "keyforge.cards" = local.gcp_secrets.DNS_VERIFICATION_KEYFORGE_CARDS
    "mklv.tech"      = local.gcp_secrets.DNS_VERIFICATION_MKLV_TECH
  }

  # Domains with a Search Console property. The CI service account verifies
  # each domain.
  search_console_domains = ["keyforge.cards"]
}

module "dns_zones" {
  source   = "${local.modules_dir}/gcp/cloud-dns-zone"
  for_each = toset(local.domains)

  domain         = each.value
  gcp_project_id = local.project_id
}

# Google domain verification TXT records for Cloud Run domain mapping
# The record also holds the Search Console token of the CI service account.
resource "google_dns_record_set" "verification" {
  for_each = local.verification_tokens

  managed_zone = module.dns_zones[each.key].zone_name
  name         = "${each.key}."
  project      = local.project_id
  rrdatas = concat(
    ["\"${each.value}\""],
    contains(local.search_console_domains, each.key) ? ["\"${data.google_site_verification_token.search_console[each.key].token}\""] : [],
  )
  ttl  = 300
  type = "TXT"
}

# Search Console domain properties

# The Site Verification API needs its own OAuth scope. The default provider
# asks only for cloud-platform.
provider "google" {
  alias                       = "siteverification"
  impersonate_service_account = local.service_account_id
  project                     = local.project_id
  region                      = local.gcp_region
  scopes = [
    "https://www.googleapis.com/auth/cloud-platform",
    "https://www.googleapis.com/auth/siteverification",
    "https://www.googleapis.com/auth/userinfo.email",
  ]
}

data "google_site_verification_token" "search_console" {
  provider = google.siteverification
  for_each = toset(local.search_console_domains)

  identifier          = each.value
  type                = "INET_DOMAIN"
  verification_method = "DNS_TXT"
}

resource "google_site_verification_web_resource" "search_console" {
  provider = google.siteverification
  for_each = toset(local.search_console_domains)

  verification_method = "DNS_TXT"

  site {
    identifier = each.value
    type       = "INET_DOMAIN"
  }

  depends_on = [google_dns_record_set.verification]
}

# The owner (dmikalova.sops.json email) is a verified owner of each property.
# The first apply added it with google_site_verification_owner. That
# resource fails its read after a create ("root object was present, but now
# absent"), so it is not kept here. Add a new owner in Search Console.
