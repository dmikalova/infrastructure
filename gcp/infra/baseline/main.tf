# GCP Baseline Configuration
# Creates: project, APIs, CI/CD service account, state bucket, budget alerts,
# the alerts topic

locals {
  billing_account_id = provider::sops::file("${local.repo_root}/secrets/gcp.sops.json").data.BILLING_ACCOUNT_ID
  owner_email        = provider::sops::file("${local.repo_root}/secrets/dmikalova.sops.json").data.email
}

# GCP Project - import existing project with: tofu import google_project.main <project-id>
resource "google_project" "main" {
  billing_account = local.billing_account_id
  name            = local.project_id
  project_id      = local.project_id

  lifecycle {
    prevent_destroy = true
  }
}

# Enable required APIs on the project
resource "google_project_service" "apis" {
  disable_on_destroy = false
  project            = google_project.main.project_id
  service            = each.value

  for_each = toset([
    "apikeys.googleapis.com",          # API Keys (the PageSpeed key)
    "artifactregistry.googleapis.com", # Artifact Registry
    "bigquery.googleapis.com",         # BigQuery (billing export)
    "chromewebstore.googleapis.com",   # Chrome Web Store (Amasser publish)
    "cloudkms.googleapis.com",         # Cloud KMS (the SOPS key)
    "billingbudgets.googleapis.com",   # Billing Budgets API
    "cloudbilling.googleapis.com",     # Cloud Billing
    "cloudscheduler.googleapis.com",   # Cloud Scheduler
    "dns.googleapis.com",              # Cloud DNS
    "iam.googleapis.com",              # IAM
    "iamcredentials.googleapis.com",   # IAM Credentials (for WIF)
    "logging.googleapis.com",          # Cloud Logging (log-based metrics)
    "monitoring.googleapis.com",       # Cloud Monitoring (alert policies)
    "pagespeedonline.googleapis.com",  # PageSpeed Insights (Lighthouse scores)
    "pubsub.googleapis.com",           # Pub/Sub (the alerts topic)
    "run.googleapis.com",              # Cloud Run
    "searchconsole.googleapis.com",    # Search Console (sitemap submits)
    "secretmanager.googleapis.com",    # Secret Manager
    "siteverification.googleapis.com", # Site Verification (Search Console owners)
  ])
}

# Disable the default Compute Engine service account
# Security hardening - we're not using VMs
resource "google_project_default_service_accounts" "disable_compute_sa" {
  action  = "DISABLE"
  project = google_project.main.project_id
}

# CI/CD Service Account using Fabric module
module "ci_service_account" {
  source = "github.com/GoogleCloudPlatform/cloud-foundation-fabric//modules/iam-service-account?ref=v60.0.0"

  name       = "tofu-ci"
  project_id = google_project.main.project_id

  iam_bindings_additive = {
    owner-token-creator = {
      member = "user:${local.owner_email}"
      role   = "roles/iam.serviceAccountTokenCreator"
    }
    # The AWS stacks run as tofu-ci and ask for an ID token of tofu-ci,
    # which AWS trusts (ADR 0011). The name is built here: the module output
    # cannot feed its own input.
    self-id-token = {
      member = "serviceAccount:tofu-ci@${google_project.main.project_id}.iam.gserviceaccount.com"
      role   = "roles/iam.serviceAccountOpenIdTokenCreator"
    }
  }

  iam_project_roles = {
    (google_project.main.project_id) = [
      "roles/artifactregistry.admin",          # Artifact Registry Admin
      "roles/bigquery.admin",                  # BigQuery Admin (billing export dataset)
      "roles/billing.projectManager",          # Manage project billing
      "roles/cloudkms.admin",                  # Cloud KMS Admin (the SOPS key ring)
      "roles/cloudscheduler.admin",            # Cloud Scheduler Admin
      "roles/dns.admin",                       # Cloud DNS Admin
      "roles/iam.roleAdmin",                   # Manage custom roles
      "roles/iam.serviceAccountAdmin",         # Manage service accounts
      "roles/iam.serviceAccountUser",          # Act as service accounts (for Cloud Run)
      "roles/iam.workloadIdentityPoolAdmin",   # Manage WIF pools
      "roles/logging.configWriter",            # Log-based metrics for alerts
      "roles/monitoring.editor",               # Alert policies and notification channels
      "roles/pubsub.admin",                    # The alerts topic and its subscription
      "roles/resourcemanager.projectIamAdmin", # Manage project IAM
      "roles/run.admin",                       # Cloud Run Admin
      "roles/secretmanager.admin",             # Secret Manager Admin
      "roles/serviceusage.apiKeysAdmin",       # Manage API keys
      "roles/serviceusage.serviceUsageAdmin",  # Enable/disable APIs
      "roles/storage.admin",                   # Manage GCS buckets
    ]
  }
}

# Project metadata permission for the CI service account
# The default labels apply to the project too. No narrow predefined role can
# update project metadata, so this custom role holds only that permission.
# These two resources use local values, not google_project.main or the
# service account module. Then they do not wait for the project update, which
# needs this grant, and a targeted apply can create them first.
resource "google_project_iam_custom_role" "project_label_updater" {
  description = "Update project metadata, such as labels"
  permissions = ["resourcemanager.projects.update"]
  project     = local.project_id
  role_id     = "projectLabelUpdater"
  title       = "Project Label Updater"
}

resource "google_project_iam_member" "ci_project_label_updater" {
  member  = "serviceAccount:${local.service_account_id}"
  project = local.project_id
  role    = google_project_iam_custom_role.project_label_updater.name
}

# Grant billing budgets permission to CI service account
resource "google_billing_account_iam_member" "ci_budgets_admin" {
  billing_account_id = local.billing_account_id
  member             = module.ci_service_account.iam_email
  role               = "roles/billing.costsManager"
}

# OpenTofu state bucket using Fabric module
module "state_bucket" {
  source = "github.com/GoogleCloudPlatform/cloud-foundation-fabric//modules/gcs?ref=v60.0.0"

  location   = local.gcp_region
  name       = "${google_project.main.project_id}-tfstate"
  project_id = google_project.main.project_id
  versioning = true

  lifecycle_rules = {
    prevent_old_versions = {
      action = {
        type = "Delete"
      }
      condition = {
        num_newer_versions = 5
        with_state         = "ARCHIVED"
      }
    }
  }
}

# Alerts topic
# Cloud Billing budgets and Cloud Monitoring alert policies publish here. A push
# subscription in gcp/infra/alerting sends each message to kestrel, which posts
# it to Discord. The topic is in this stack because the budget is.
resource "google_pubsub_topic" "alerts" {
  name    = "alerts"
  project = google_project.main.project_id

  # Undelivered alerts are kept a day. An older alert is no longer news.
  message_retention_duration = "86400s"

  depends_on = [google_project_service.apis]
}

# Cloud Billing publishes the budget notifications as this account.
resource "google_pubsub_topic_iam_member" "alerts_budget_publisher" {
  member  = "serviceAccount:billing-budget-alert@system.gserviceaccount.com"
  project = google_project.main.project_id
  role    = "roles/pubsub.publisher"
  topic   = google_pubsub_topic.alerts.name
}

# Budget alerts
# Billing account budget (covers all projects under this billing account)
resource "google_billing_budget" "monthly" {
  billing_account = local.billing_account_id
  display_name    = "billing-account-monthly-budget"

  # The email to the billing admins stays. The topic also sends each update to
  # kestrel, which posts a threshold to Discord once.
  all_updates_rule {
    disable_default_iam_recipients   = false
    enable_project_level_recipients  = false
    monitoring_notification_channels = []
    pubsub_topic                     = google_pubsub_topic.alerts.id
    schema_version                   = "1.0"
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = "10" # USD per month
    }
  }

  threshold_rules {
    spend_basis       = "CURRENT_SPEND"
    threshold_percent = 0.5
  }

  threshold_rules {
    spend_basis       = "CURRENT_SPEND"
    threshold_percent = 0.8
  }

  threshold_rules {
    spend_basis       = "CURRENT_SPEND"
    threshold_percent = 1.0
  }
}

# Billing export dataset
# Cloud Billing writes the standard and detailed usage cost exports here.
# Google has no API to turn the export on: enable both exports in the console
# (Billing > Billing export > BigQuery export) and point them at this dataset.
# The data is a few MB per year, inside the BigQuery free tier, so it has no
# expiration.
resource "google_bigquery_dataset" "billing_export" {
  dataset_id    = "billing_export"
  description   = "Cloud Billing standard and detailed usage cost export"
  friendly_name = "Billing export"
  location      = "US"
  project       = google_project.main.project_id

  # tofu-ci creates this dataset, so it needs its BigQuery role first.
  depends_on = [google_project_service.apis, module.ci_service_account]
}

# Cloud KMS key for SOPS
# SOPS encrypts each value with a data key. This symmetric KMS key wraps the
# data key, so no public-key algorithm protects the files in git (ADR 0002).
# CI decrypts as tofu-ci through workload identity federation, and the owner
# decrypts with gcloud application default credentials. A key ring and its
# keys can never be deleted, so the names are final.
resource "google_kms_key_ring" "sops" {
  location = "global"
  name     = "sops"
  project  = google_project.main.project_id

  depends_on = [google_project_service.apis, module.ci_service_account]
}

resource "google_kms_crypto_key" "sops" {
  key_ring        = google_kms_key_ring.sops.id
  name            = "sops"
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = "31536000s" # One year. Old versions still decrypt.

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_kms_crypto_key_iam_member" "sops" {
  crypto_key_id = google_kms_crypto_key.sops.id
  member        = each.value
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"

  for_each = {
    ci    = module.ci_service_account.iam_email
    owner = "user:${local.owner_email}"
  }
}

# PageSpeed Insights API key for Lighthouse scores of the public sites
# The key can call only the PageSpeed API. It reads public pages and has no
# access to project data.
resource "google_apikeys_key" "pagespeed" {
  display_name = "PageSpeed Insights"
  name         = "pagespeed"
  project      = google_project.main.project_id

  restrictions {
    api_targets {
      service = "pagespeedonline.googleapis.com"
    }
  }

  depends_on = [google_project_service.apis, module.ci_service_account]
}

# The project-standards pagespeed mage target reads this secret.
module "pagespeed_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  data = {
    PAGESPEED_API_KEY = google_apikeys_key.pagespeed.key_string
  }
  project_id = google_project.main.project_id
  secret_id  = "pagespeed"
}


# Prevent destruction of state bucket
resource "terraform_data" "prevent_state_bucket_destroy" {
  input = module.state_bucket.name

  lifecycle {
    prevent_destroy = true
  }
}
