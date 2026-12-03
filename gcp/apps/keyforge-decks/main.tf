# keyforge-decks Cloud Run service
#
# The KeyForge deck gallery at decks.keyforge.cards. The service loads the deck
# index from the mklv-keyforge-data bucket at boot and holds it in memory. It
# then applies the live deck updates from the keyforge_data schema. A person
# can ask for a deck refresh, and the service adds it to the refresh queue in
# the same schema. The feedback button posts to the Discord feedback webhook.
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
# secret. The service uses the same role for now.

module "keyforge_data_db" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    keyforge_data = "keyforge-data-db"
  }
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

  env_vars = {
    DATASET_URL    = "https://storage.googleapis.com/mklv-keyforge-cards-public/data/latest.json"
    DECK_INDEX_URL = "gs://mklv-keyforge-data/decks/index/manifest.json"
    # The site wakes data.keyforge.cards after it adds a refresh request.
    DATA_RUN_URL = "https://data.keyforge.cards/run"
    GOMEMLIMIT   = "1600MiB"
  }

  secrets = {
    # The app uses the transaction pooler. The crawler on den makes the
    # tables, so the app needs no session URL.
    DATABASE_URL_TRANSACTION = module.keyforge_data_db.json.keyforge_data.DATABASE_URL_TRANSACTION

    # Feedback from the site goes to the Discord feedback channel.
    DISCORD_WEBHOOK = local.discord_secrets.FEEDBACK_WEBHOOK_URL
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
