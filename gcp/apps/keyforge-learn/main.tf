# keyforge-learn Cloud Run service
#
# The KeyForge learn-to-play guide and rules glossary at
# learn.keyforge.cards. The service has no database and no dataset. The guide
# and the glossary are embedded in the binary. Its one secret is the Discord
# webhook that the feedback button posts to.

locals {
  app_name        = "keyforge-learn"
  domain          = "keyforge.cards"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Cloud Run
#
# The module maps learn.keyforge.cards and creates its CNAME in the
# keyforge-cards managed zone.

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  subdomain      = "learn"
  domain         = local.domain
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region

  secrets = {
    # Feedback from the site goes to the Discord feedback channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
  }
}
