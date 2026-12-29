# keyforge-data
#
# keyforge-data owns all KeyForge data: the cards and the decks. The Cloud Run
# service data.keyforge.cards serves the deck refresh queue and reads the new
# decks of Master Vault (kfdata serve). den runs the deck backfill.
#
# - The keyforge_data schema holds deck_delta and deck_refresh. The deck
#   crawler on den writes them. The decks site reads deck_delta and adds rows
#   to deck_refresh.
# - The mklv-keyforge-data bucket holds derived data, such as the deck index
#   that `kfdata build-index` builds on den every hour.
#
# See keyforge-data/docs/adr/0009-deck-catalog-is-an-in-memory-roaring-index.md.

locals {
  app_name  = "keyforge-data"
  domain    = "keyforge.cards"
  subdomain = "data"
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

# The Cloud Run module owns the bucket mklv-keyforge-data (bucket_soft_delete
# off). It was google_storage_bucket.data before the service.
moved {
  from = google_storage_bucket.data
  to   = module.cloud_run.google_storage_bucket.bucket
}

# Cloud Run
#
# data.keyforge.cards runs `kfdata serve` with request billing. POST /run
# drains the refresh queue, and the scheduled job adds the read of the new
# decks every 10 minutes. The work runs inside the request, under the 300 s
# request timeout. The decks site calls /run after it adds a request. The
# service checks the Google ID token of each call against
# KFDATA_RUN_CALLERS.
#
# One instance at most: the service is one Master Vault client, and its
# learned pace is one file in the bucket.

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name           = local.app_name
  subdomain          = local.subdomain
  domain             = local.domain
  gcp_project_id     = local.project_id
  gcp_region         = local.gcp_region
  memory             = "1Gi"
  max_instance_count = 1
  bucket_soft_delete = false

  env_vars = {
    # The service writes the decks of its deck_delta rows as segment objects
    # here, and not in the rows. A reader then takes the decks from the
    # bucket, and Supabase bills no egress for them (keyforge-data ADR 0009).
    KFDATA_DELTA_URL = "gs://mklv-keyforge-data/decks/delta"
    KFDATA_RUN_CALLERS = join(",", [
      "${local.app_name}-scheduler@${local.project_id}.iam.gserviceaccount.com",
      "keyforge-decks-run@${local.project_id}.iam.gserviceaccount.com",
    ])
  }

  secrets = {
    # deckdb runs the migration and the queue, so the service uses the
    # session pooler, as the crawler on den does.
    KFDATA_DATABASE_URL = module.app_database.database_url_session
  }

  scheduled_jobs = [
    {
      name     = "tail"
      schedule = "*/10 * * * *"
      path     = "/run?tail=1"
    },
  ]
}

# The service writes its records, its linked objects, and its pacer state
# to gs://mklv-keyforge-cards/raw/mv-live, and reads the stored accolades
# under raw/mv. The keyforge-cards stack owns that bucket.
resource "google_storage_bucket_iam_member" "writes_raw" {
  bucket = "mklv-keyforge-cards"
  member = "serviceAccount:${module.cloud_run.service_account_email}"
  role   = "roles/storage.objectAdmin"
}

# The service copies the image of a new accolade to images/accolades/ of the
# public bucket when a deck fetch brings it (keyforge-data ADR 0014). The
# keyforge-cards stack owns that bucket. objectCreator, because a copy never
# changes. The bucket is public, so the list of the copies needs no grant.
resource "google_storage_bucket_iam_member" "copies_accolades" {
  bucket = "mklv-keyforge-cards-public"
  member = "serviceAccount:${module.cloud_run.service_account_email}"
  role   = "roles/storage.objectCreator"

  condition {
    title      = "accolade-images"
    expression = "resource.name.startsWith(\"projects/_/buckets/mklv-keyforge-cards-public/objects/images/accolades/\")"
  }
}
