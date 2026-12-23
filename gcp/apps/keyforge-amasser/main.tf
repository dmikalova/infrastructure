# keyforge-amasser store publish
#
# The publish workflow of keyforge-amasser (ADR 0005) signs in through WIF as
# its own service account. Only that repository can use the account. The
# account uploads to the Chrome Web Store, reads the AMO keys, and reads the
# Discord webhook for the release post.

data "google_project" "main" {
  project_id = local.project_id
}

locals {
  amasser_repo    = "dmikalova/keyforge-amasser"
  amasser_secrets = provider::sops::file("${local.repo_root}/secrets/amasser.sops.json").data
  github_wif_pool = "projects/${data.google_project.main.number}/locations/global/workloadIdentityPools/github"
}

# The Chrome Web Store dashboard must list this account, or the API refuses
# the upload.
resource "google_service_account" "publish" {
  account_id   = "amasser-publish"
  description  = "Publishes the Amasser extension to the Chrome Web Store and AMO"
  display_name = "Amasser Publish"
  project      = local.project_id
}

resource "google_service_account_iam_member" "publish_wif" {
  member             = "principalSet://iam.googleapis.com/${local.github_wif_pool}/attribute.repository/${local.amasser_repo}"
  role               = "roles/iam.workloadIdentityUser"
  service_account_id = google_service_account.publish.name
}

# The AMO JWT issuer and secret and the Chrome Web Store publisher ID.
module "amasser_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  data       = local.amasser_secrets
  project_id = local.project_id
  secret_id  = "amasser"
}

resource "google_secret_manager_secret_iam_member" "amasser_publish" {
  member    = "serviceAccount:${google_service_account.publish.email}"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = module.amasser_secret.secret_id
}

resource "google_secret_manager_secret_iam_member" "discord_publish" {
  member    = "serviceAccount:${google_service_account.publish.email}"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = "discord"
}
