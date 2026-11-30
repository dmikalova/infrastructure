# keyforge-gallery Cloud Run service
#
# The KeyForge card gallery at gallery.keyforge.cards. The service has no
# database. It reads the card dataset from the public keyforge-cards bucket
# and reloads it when the dataset changes, so a new dataset does not need a
# deploy. Its one secret is the Discord webhook that the feedback button
# posts to.
#
# The stack was keyforge-card-search at search.keyforge.cards until
# 2026-11-27, and keyforge-card-gallery until 2026-11-30. Its state moved with
# it each time, so each rename replaced the old service.

locals {
  app_name        = "keyforge-card-gallery"
  domain          = "keyforge.cards"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Cloud Run
#
# The module maps gallery.keyforge.cards and creates its CNAME in the
# keyforge-cards managed zone.

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  # Off for the rename to keyforge-gallery. The service keeps its old name in
  # this apply, and the next apply replaces it.
  deletion_protection = false
  app_name            = local.app_name
  subdomain           = "gallery"
  domain              = local.domain
  gcp_project_id      = local.project_id
  gcp_region          = local.gcp_region

  env_vars = {
    DATASET_URL = "https://storage.googleapis.com/mklv-keyforge-cards-public/data/latest.json"
  }

  secrets = {
    # Feedback from the site goes to the Discord feedback channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
  }
}
