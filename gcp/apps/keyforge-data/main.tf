# keyforge-data
#
# keyforge-data owns all KeyForge data: the cards and the decks. This stack
# has no Cloud Run service yet. data.keyforge.cards comes later.
#
# - The keyforge_data schema holds deck_delta and deck_refresh. The deck
#   crawler on den writes them. The decks site reads deck_delta and adds rows
#   to deck_refresh.
# - The mklv-keyforge-data bucket holds derived data, such as the deck index
#   that `kfdata build-index` builds on den every hour.
#
# See keyforge-data/docs/adr/0009-deck-catalog-is-an-in-memory-roaring-index.md.

locals {
  app_name = "keyforge-data"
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

# Database Secret
#
# No Cloud Run service holds these URLs yet, so they get their own secret. The
# den/secrets stack copies the session URL into the den-host secret for the
# crawler. The keyforge-decks stack gives the transaction URL to the decks site.

module "database_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "${local.app_name}-db"
  data = {
    DATABASE_URL_SESSION     = module.app_database.database_url_session
    DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction
  }
}

# Derived Data Bucket
#
# A build can make all of this data again from the raw store, so the bucket
# keeps no old copies: soft delete and versioning are off. The build deletes
# its old snapshots itself. A lifecycle rule by age could delete the current
# snapshot, so the bucket has none. The den/secrets stack grants the den
# crawler write access.

resource "google_storage_bucket" "data" {
  force_destroy               = false
  location                    = local.gcp_region
  name                        = "mklv-${local.app_name}"
  project                     = local.project_id
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  versioning {
    enabled = false
  }
}
