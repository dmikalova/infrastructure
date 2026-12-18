# keyforge-cards Cloud Run service
#
# Landing pages for keyforge.cards served from a single Cloud Run service.
# The app routes by request host to serve the apex site plus the amasser
# subdomain, so both domains map to this one service. www.keyforge.cards maps
# here too, and the app sends it to keyforge.cards with a 301.
# bingo.keyforge.cards moved to the keyforge-bingo service.

locals {
  app_name        = "keyforge-cards"
  domain          = "keyforge.cards"
  subdomains      = ["amasser", "www"]
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Cloud Run Service
#
# The module creates the apex (keyforge.cards) domain mapping and A/AAAA
# records. warm defaults to true, so the mklv warming service keeps it warm.
#
# The public bucket, mklv-keyforge-cards-public, holds assets every
# keyforge.cards site reads. Card images live under images/cards/<set>/. A
# path never changes content, so the upload marks each image immutable:
#
#   gcloud storage rsync --recursive \
#     --cache-control="public, max-age=31536000, immutable" \
#     <images dir> gs://mklv-keyforge-cards-public/images/cards

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name              = local.app_name
  domain                = local.domain
  gcp_project_id        = local.project_id
  gcp_region            = local.gcp_region
  public_bucket_enabled = true
  subdomain             = "" # Deploy to apex domain (keyforge.cards)

  secrets = {
    # Feedback from keyforge.cards and amasser goes to the Discord feedback
    # channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
  }
}

# Subdomain Domain Mappings
#
# amasser.keyforge.cards and www.keyforge.cards map to the same service for
# host-based routing.

resource "google_cloud_run_domain_mapping" "subdomains" {
  for_each = toset(local.subdomains)

  location = local.gcp_region
  name     = "${each.value}.${local.domain}"
  project  = local.project_id

  metadata {
    namespace = local.project_id
  }

  spec {
    route_name = module.cloud_run.service_name
  }
}

resource "google_dns_record_set" "subdomains" {
  for_each = toset(local.subdomains)

  managed_zone = replace(local.domain, ".", "-")
  name         = "${each.value}.${local.domain}."
  project      = local.project_id
  rrdatas      = ["ghs.googlehosted.com."]
  ttl          = 300
  type         = "CNAME"
}
