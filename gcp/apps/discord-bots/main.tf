# discord-bots Cloud Run service and Gateway instance
#
# The Discord bots of keyforge.cards and mklv.tech. The service at bots.keyforge.cards
# answers the slash commands, which Discord posts to its interactions
# endpoint. The Gateway instance stays connected to Discord and answers the
# [card name] brackets in messages, which only the Gateway delivers. Postgres
# holds the settings of each Discord server.

locals {
  app_name        = "discord-bots"
  domain          = "keyforge.cards"
  subdomain       = "bots"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Database

module "supabase_config" {
  source = "${local.modules_dir}/supabase/config"

  project_id  = local.project_id
  secret_name = "supabase-mklv"
}

# Session pooler (port 5432): IPv4 + prepared statements - required for Terraform DDL
# Transaction pooler (port 6543): IPv4, no prepared statements - used for app runtime
provider "postgresql" {
  connect_timeout = 15
  database        = module.supabase_config.values.db_name
  host            = module.supabase_config.values.db_session_host
  password        = module.supabase_config.values.db_password
  port            = tonumber(module.supabase_config.values.db_session_port)
  scheme          = "postgres"
  superuser       = false
  username        = module.supabase_config.values.db_user
}

module "app_database" {
  source = "${local.modules_dir}/supabase/app-database"

  app_name             = local.app_name
  supabase_project_ref = module.supabase_config.values.project_ref
  supabase_region      = module.supabase_config.values.region
}

# Codex bot secret
#
# The keyforge-codex stack makes the bearer secret of the Codex bot API. The
# Gateway instance sends it to read the rulings that wait for review.

module "codex_bot" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    codex = "keyforge-codex-bot"
  }
}

# Cloud Run
#
# Discord drops an interaction that gets no answer in 3 seconds, so the
# service stays in the central warming (warm = true by default).

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  domain         = local.domain
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region
  subdomain      = local.subdomain

  secrets = {
    # CI reads the session URL to apply db/schema.hcl. The app uses the
    # transaction pooler.
    DATABASE_URL_SESSION     = module.app_database.database_url_session
    DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction
    # One <NAME>_BOT_TOKEN per Discord application. The app serves each bot
    # that has a token, and reads its application ID and public key from
    # Discord. The keyforge application is also the Discord sign-in.
    KEYFORGE_BOT_TOKEN = local.discord_secrets.KEYFORGE_BOT_TOKEN
    CODEX_BOT_SECRET   = module.codex_bot.json.codex.CODEX_BOT_SECRET
  }
}

# Gateway
#
# A Cloud Run instance (Preview) runs all the time, unlike a service, whose
# CPU stops between requests and drops the Gateway connection.

module "gateway" {
  source = "${local.modules_dir}/gcp/cloud-run-instance"

  app_name              = local.app_name
  config_secret_id      = module.cloud_run.config_secret_id
  config_secret_version = module.cloud_run.config_secret_version
  gcp_project_id        = local.project_id
  gcp_region            = local.gcp_region
  role_name             = "gateway"

  # Cloud Run answers 500 to each container change of the instance, also of
  # a new one. A create works, so a deploy replaces the instance with the
  # image of the release.
  deletion_protection = false
  # The digest of 0.19.1: the GHCR proxy kept a stale "not found" for the tag.
  image       = "us-west1-docker.pkg.dev/mklv-infrastructure/ghcr/dmikalova/discord-bots@sha256:b4c890fac6fb4e6eb0d7a3cf0c67b080d9afe0f5312457e0fb21f49feb121416"
  replace_key = "0.19.1"

  # The instance runs as the service account of the main service and reads
  # its secret, so both must exist first.
  depends_on = [module.cloud_run]
}
