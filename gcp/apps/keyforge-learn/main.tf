# keyforge-learn Cloud Run service
#
# The KeyForge learn-to-play guide at learn.keyforge.cards. The guide is
# embedded in the binary. The rules glossary and the rulings moved to the
# keyforge-codex stack.

locals {
  app_name        = "keyforge-learn"
  domain          = "keyforge.cards"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Database
#
# The rulings moved to the keyforge_codex schema, and the keyforge_learn
# schema is dropped. The backup is a pg_dump of 2026-12-23.
#
# Tofu cannot drop keyforge-learn-role: its REASSIGN OWNED names the pooler
# user, which is not a role. So tofu forgets the role, and an admin drops it
# in SQL. The provider stays for this apply: remove it in the next change.

removed {
  from = module.app_database.postgresql_role.app

  lifecycle {
    destroy = false
  }
}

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
