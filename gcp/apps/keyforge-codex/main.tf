# keyforge-codex Cloud Run service
#
# Codex: the KeyForge rules glossary and the rulings manager at
# codex.keyforge.cards. Postgres holds the rulings and their review: drafts,
# approvals and revisions. Only signed-in users with a Codex role see the
# manager under /manage.
#
# The split from keyforge-learn: the cutover moved the codex.keyforge.cards
# mapping and the rulings feed here from the learn stack.

locals {
  app_name        = "keyforge-codex"
  domain          = "keyforge.cards"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
  # The bot password of Archon Arcana, for the save of an export.
  aa_secrets = provider::sops::file("${local.repo_root}/secrets/archon-arcana.sops.json").data
  # The shared public bucket of the keyforge-cards stack.
  public_bucket = "mklv-keyforge-cards-public"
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

# Bot secret
#
# The Discord bot sends this bearer secret to the Codex bot API, which lists
# the rulings that wait for review. No person chose it, so tofu makes it.
# The discord-bots stack reads it from the keyforge-codex-bot secret.

resource "random_password" "bot_secret" {
  length  = 48
  special = false
}

module "bot_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "${local.app_name}-bot"
  data = {
    CODEX_BOT_SECRET = random_password.bot_secret.result
    # The bearer secret of the login service API.
    LOGIN_SERVICE_SECRET = module.login_service.json.login.LOGIN_SERVICE_SECRET
  }
}

# Login service secret
#
# The login stack makes the bearer secret of the login service API. Codex
# uses it to find the user of a Discord account that reacts to an
# assessment post.

module "login_service" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    login = "login-service"
  }
}

# Cloud Run
#
# The module maps codex.keyforge.cards and creates its CNAME in the
# keyforge-cards managed zone.

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  subdomain      = "codex"
  domain         = local.domain
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region

  env_vars = {
    # The login service exports and deletes the rulings data of a person
    # (login ADR 0004). Only its service account may call those endpoints.
    ACCOUNT_DATA_CALLERS = "login-run@${local.project_id}.iam.gserviceaccount.com"
    # Codex writes the published rulings to rulings/latest.json in this
    # bucket for the other keyforge.cards sites (codex docs/rulings-feed.md).
    RULINGS_FEED_BUCKET = local.public_bucket
  }

  secrets = {
    # CI reads the session URL to apply db/schema.hcl. The app uses the
    # transaction pooler.
    DATABASE_URL_SESSION     = module.app_database.database_url_session
    DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction
    # Feedback from the site goes to the Discord feedback channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
    # The bearer secret of the Discord bot for the Codex bot API.
    CODEX_BOT_SECRET = random_password.bot_secret.result
    # The bearer secret of the login service API.
    LOGIN_SERVICE_SECRET = module.login_service.json.login.LOGIN_SERVICE_SECRET
    # The bot password of Archon Arcana. An admin or a timing chart editor
    # saves an export with it (codex docs/archon-arcana.md).
    AA_BOT_USERNAME = local.aa_secrets.BOT_USERNAME
    AA_BOT_PASSWORD = local.aa_secrets.BOT_PASSWORD
  }
}

# Rulings feed
#
# Codex may write only under rulings/ in the shared public bucket. objectUser
# has the delete permission that an upload over an object needs.

resource "google_storage_bucket_iam_member" "rulings_feed" {
  bucket = local.public_bucket
  member = "serviceAccount:${module.cloud_run.service_account_email}"
  role   = "roles/storage.objectUser"

  condition {
    title       = "rulings-feed-only"
    description = "Only the objects under rulings/"
    expression  = "resource.name.startsWith(\"projects/_/buckets/${local.public_bucket}/objects/rulings/\")"
  }
}
