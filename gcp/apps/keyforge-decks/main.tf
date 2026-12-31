# keyforge-decks Cloud Run service
#
# The KeyForge deck gallery at decks.keyforge.cards. The service loads the deck
# index from the mklv-keyforge-data bucket at boot and holds it in memory. It
# then applies the live deck updates from the keyforge_data schema. A person
# can ask for a deck refresh, and the service adds it to the refresh queue in
# the same schema. A signed-in person can mark a deck as theirs, and keep
# private notes and tags on a deck. The service keeps these rows in its own
# keyforge_decks schema. The feedback button posts to the Discord feedback
# webhook.
#
# See keyforge-data/docs/adr/0009-deck-catalog-is-an-in-memory-roaring-index.md.

locals {
  app_name        = "keyforge-decks"
  domain          = "keyforge.cards"
  subdomain       = "decks"
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# Database
#
# The keyforge-data stack owns the keyforge_data schema, its role, and this
# secret. The service reads the deck rows and writes the refresh queue with
# that role.

module "keyforge_data_db" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    keyforge_data = "keyforge-data-db"
  }
}

# The service owns the keyforge_decks schema and its role: the decks of each
# person, the notes, the tags and the sharing setting. Only this service uses
# them. CI applies db/schema.hcl of the app with the session URL.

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

# Cloud Run
#
# The module maps decks.keyforge.cards and creates its CNAME in the
# keyforge-cards managed zone. The deck index of 3.6M decks has a live heap
# of about 1.1 GiB, and about 1.25 GiB with full caches. GOMEMLIMIT keeps the
# Go heap below the 2Gi limit (keyforge-data ADR 0009).

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  subdomain      = local.subdomain
  domain         = local.domain
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region
  memory         = "2Gi"

  # Cloud Run holds the request that starts a second instance until that
  # instance loads the index (12 to 19 s). One instance answers sooner.
  max_instance_count = 1

  env_vars = {
    # The login service exports and deletes the deck data of a person
    # (login ADR 0004). Only its service account may call those endpoints.
    ACCOUNT_DATA_CALLERS = "login-run@${local.project_id}.iam.gserviceaccount.com"
    DATASET_URL          = "https://storage.googleapis.com/mklv-keyforge-cards-public/data/latest.json"
    DECK_INDEX_URL       = "gs://mklv-keyforge-data/decks/index/manifest.json"
    # The site wakes data.keyforge.cards after it adds a refresh request.
    DATA_RUN_URL = "https://data.keyforge.cards/run"
    GOMEMLIMIT   = "1600MiB"
    # The render service draws the deck list images.
    RENDER_URL = module.render.service_url
  }

  secrets = {
    # The keyforge_data role, on the transaction pooler. The crawler on den
    # makes those tables.
    DATABASE_URL_TRANSACTION = module.keyforge_data_db.json.keyforge_data.DATABASE_URL_TRANSACTION

    # The keyforge_decks role. CI reads the session URL to apply
    # db/schema.hcl. The app uses the transaction pooler.
    DATABASE_URL_SESSION           = module.app_database.database_url_session
    DECKS_DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction

    # Feedback from the site goes to the Discord feedback channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
  }
}

# Render Service
#
# The render service draws the deck list images for the site, so a burst of
# image requests does not take the CPU of the pages. It runs the image of the
# site with MODE=render and loads no deck index. It is private: only the
# service account of the site can call it, with an ID token. The warming
# service sends no ID token, so the render service is not warm
# (ADR 0011). The site gets its URL as RENDER_URL.

module "render" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  create_shared  = false
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region
  invokers       = [module.cloud_run.service_account_email]
  public         = false
  service_name   = "${local.app_name}-render"
  warm           = false

  env_vars = {
    MODE = "render"
  }
}

# Deck Index
#
# The bucket belongs to the keyforge-data stack. The service only reads the
# index.

resource "google_storage_bucket_iam_member" "reads_deck_index" {
  bucket = "mklv-keyforge-data"
  member = "serviceAccount:${module.cloud_run.service_account_email}"
  role   = "roles/storage.objectViewer"
}
