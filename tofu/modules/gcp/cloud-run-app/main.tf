locals {
  service_name = var.service_name != null ? var.service_name : var.app_name

  # The main service of an app creates the service account and the bucket. An
  # extra service of the app (create_shared = false) uses the ones of the main
  # service. The module names them from app_name (ADR 0011).
  bucket_name           = var.create_shared ? google_storage_bucket.bucket[0].name : "mklv-${var.app_name}"
  service_account_email = var.create_shared ? google_service_account.cloud_run[0].email : "${var.app_name}-run@${var.gcp_project_id}.iam.gserviceaccount.com"
}

# Secrets

resource "google_secret_manager_secret" "app_config" {
  count = length(var.secrets) > 0 ? 1 : 0

  project   = var.gcp_project_id
  secret_id = "${var.app_name}-config"

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "app_config" {
  count = length(var.secrets) > 0 ? 1 : 0

  secret      = google_secret_manager_secret.app_config[0].id
  secret_data = jsonencode(var.secrets)
}

# Service Account

resource "google_service_account" "cloud_run" {
  count = var.create_shared ? 1 : 0

  account_id   = "${var.app_name}-run"
  description  = "Cloud Run service account for ${var.app_name}"
  display_name = "${var.app_name} Cloud Run"
  project      = var.gcp_project_id
}

moved {
  from = google_service_account.cloud_run
  to   = google_service_account.cloud_run[0]
}

resource "google_secret_manager_secret_iam_member" "cloud_run_access" {
  count = length(var.secrets) > 0 ? 1 : 0

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.app_config[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${local.service_account_email}"
}

# Storage Bucket

resource "google_storage_bucket" "bucket" {
  count = var.create_shared ? 1 : 0

  force_destroy               = false
  location                    = var.gcp_region
  name                        = "mklv-${var.app_name}"
  project                     = var.gcp_project_id
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true

  dynamic "soft_delete_policy" {
    for_each = var.bucket_soft_delete ? [] : [1]
    content {
      retention_duration_seconds = 0
    }
  }

  dynamic "lifecycle_rule" {
    for_each = var.bucket_lifecycle_rules
    content {
      action {
        type = "Delete"
      }
      condition {
        age            = lifecycle_rule.value.age_days
        matches_prefix = [lifecycle_rule.value.prefix]
        with_state     = "ANY"
      }
    }
  }
}

moved {
  from = google_storage_bucket.bucket
  to   = google_storage_bucket.bucket[0]
}

resource "google_storage_bucket_iam_member" "bucket_storage" {
  count = var.create_shared ? 1 : 0

  bucket = google_storage_bucket.bucket[0].name
  member = "serviceAccount:${local.service_account_email}"
  role   = "roles/storage.objectAdmin"
}

moved {
  from = google_storage_bucket_iam_member.bucket_storage
  to   = google_storage_bucket_iam_member.bucket_storage[0]
}

# Public Storage Bucket
#
# Anyone may read its objects at
# https://storage.googleapis.com/mklv-<app_name>-public/<path>. Google's edge
# caches a public object for as long as its Cache-Control says. GCS has no
# bucket default for Cache-Control, so the upload sets it on each object.

resource "google_storage_bucket" "public" {
  count = var.public_bucket_enabled ? 1 : 0

  force_destroy               = false
  location                    = var.gcp_region
  name                        = "mklv-${var.app_name}-public"
  project                     = var.gcp_project_id
  public_access_prevention    = "inherited"
  uniform_bucket_level_access = true

  cors {
    max_age_seconds = 86400
    method          = ["GET", "HEAD"]
    origin          = ["*"]
    response_header = ["Content-Type"]
  }
}

resource "google_storage_bucket_iam_member" "public_read" {
  count = var.public_bucket_enabled ? 1 : 0

  bucket = google_storage_bucket.public[0].name
  member = "allUsers"
  role   = "roles/storage.objectViewer"
}

resource "google_storage_bucket_iam_member" "public_storage" {
  count = var.public_bucket_enabled ? 1 : 0

  bucket = google_storage_bucket.public[0].name
  member = "serviceAccount:${local.service_account_email}"
  role   = "roles/storage.objectAdmin"
}

# Cloud Run Service

resource "google_cloud_run_v2_service" "app" {
  deletion_protection = var.deletion_protection
  ingress             = "INGRESS_TRAFFIC_ALL"
  location            = var.gcp_region
  name                = local.service_name
  project             = var.gcp_project_id

  # CI deploys the image to every service with the label app=<app_name>
  # (ADR 0011).
  labels = {
    app  = var.app_name
    warm = tostring(var.warm)
  }

  template {
    service_account = local.service_account_email

    # Apps read their config once at boot, and a scheduled job can keep one
    # instance alive forever. Naming the config version here makes a secret
    # change a template change, so Cloud Run rolls a new revision and every
    # instance boots on the new config.
    annotations = length(var.secrets) > 0 ? {
      # The version number inherits secret_data's sensitivity, but is not secret.
      "mklv.tech/config-version" = nonsensitive(google_secret_manager_secret_version.app_config[0].version)
    } : {}

    containers {
      image = "us-docker.pkg.dev/cloudrun/container/hello"

      env {
        name  = "BUCKET_NAME"
        value = local.bucket_name
      }

      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "volume_mounts" {
        for_each = length(var.secrets) > 0 ? [1] : []
        content {
          name       = "app-config"
          mount_path = "/secrets"
        }
      }

      resources {
        cpu_idle          = true
        startup_cpu_boost = true
        limits = {
          cpu    = "1"
          memory = var.memory
        }
      }
    }

    # Sidecar containers
    dynamic "containers" {
      for_each = var.sidecars
      content {
        name    = containers.value.name
        image   = containers.value.image
        command = containers.value.command
        args    = containers.value.args


        dynamic "env" {
          for_each = containers.value.env
          content {
            name  = env.key
            value = env.value
          }
        }

        resources {
          cpu_idle          = true
          startup_cpu_boost = true
          limits = {
            cpu    = containers.value.cpu
            memory = containers.value.memory
          }
        }
      }
    }

    dynamic "volumes" {
      for_each = length(var.secrets) > 0 ? [1] : []
      content {
        name = "app-config"
        secret {
          secret = google_secret_manager_secret.app_config[0].secret_id
          items {
            version = "latest"
            path    = "config.json"
          }
        }
      }
    }

    scaling {
      max_instance_count = var.max_instance_count
      min_instance_count = 0
    }
  }

  depends_on = [
    google_secret_manager_secret_iam_member.cloud_run_access,
    google_secret_manager_secret_version.app_config,
  ]

  lifecycle {
    ignore_changes = [
      client,
      client_version,
      template[0].containers[0].image,
      template[0].revision,
      # A job outside OpenTofu sets it to roll a new revision, such as the
      # deck index build of keyforge-data.
      template[0].annotations["mklv.tech/index-version"],
    ]

    # The main service of the app owns the secret and the public bucket.
    precondition {
      condition     = var.create_shared || (length(var.secrets) == 0 && !var.public_bucket_enabled)
      error_message = "A service with create_shared = false makes no secret and no public bucket. Set them on the main service of the app."
    }
  }
}

# Invokers
#
# A public service lets anyone call it. A private service (public = false)
# lets only the invokers call it, with a Google ID token. The ingress of a
# private service stays INGRESS_TRAFFIC_ALL: IAM protects it, not the network.

resource "google_cloud_run_v2_service_iam_member" "public" {
  count = var.public ? 1 : 0

  location = google_cloud_run_v2_service.app.location
  member   = "allUsers"
  name     = google_cloud_run_v2_service.app.name
  project  = var.gcp_project_id
  role     = "roles/run.invoker"
}

moved {
  from = google_cloud_run_v2_service_iam_member.public
  to   = google_cloud_run_v2_service_iam_member.public[0]
}

resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invokers)

  location = google_cloud_run_v2_service.app.location
  member   = "serviceAccount:${each.value}"
  name     = google_cloud_run_v2_service.app.name
  project  = var.gcp_project_id
  role     = "roles/run.invoker"
}

# Allow GitHub Actions deploy SA to act as Cloud Run service account. An extra
# service of the app uses the service account of the main service, so this
# grant covers it too.
resource "google_service_account_iam_member" "deploy_can_act_as" {
  count = var.create_shared ? 1 : 0

  member             = "serviceAccount:github-actions-deploy@${var.gcp_project_id}.iam.gserviceaccount.com"
  role               = "roles/iam.serviceAccountUser"
  service_account_id = google_service_account.cloud_run[0].name
}

moved {
  from = google_service_account_iam_member.deploy_can_act_as
  to   = google_service_account_iam_member.deploy_can_act_as[0]
}

resource "google_secret_manager_secret_iam_member" "deploy_access" {
  count = length(var.secrets) > 0 ? 1 : 0

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.app_config[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:github-actions-deploy@${var.gcp_project_id}.iam.gserviceaccount.com"
}

# Custom Domain
#
# PREREQUISITE: The Tofu service account must be a verified owner of the domain
# in Google Search Console. Without this, domain mapping creation will fail with:
# "Caller is not authorized to administer the domain"
#
# To fix:
# 1. Go to https://search.google.com/search-console
# 2. Select the domain property (e.g., example.com)
# 3. Settings → Users and permissions → Add user
# 4. Add the service account email as Owner
#
# This is a one-time manual setup per domain.

locals {
  # subdomain defaults to the service name, set to "" for apex domain
  subdomain_prefix = var.subdomain != null ? var.subdomain : local.service_name
  custom_domain    = var.domain != "" ? (local.subdomain_prefix != "" ? "${local.subdomain_prefix}.${var.domain}" : var.domain) : ""
  dns_zone_name    = var.domain != "" ? replace(var.domain, ".", "-") : ""
  # Apex domains need A records, subdomains use CNAME
  is_apex_domain = local.subdomain_prefix == "" && var.domain != ""
}

# Domain mapping for custom domain (conditional)
resource "google_cloud_run_domain_mapping" "custom" {
  count = local.custom_domain != "" ? 1 : 0

  location = google_cloud_run_v2_service.app.location
  name     = local.custom_domain
  project  = var.gcp_project_id

  metadata {
    namespace = var.gcp_project_id
  }

  spec {
    route_name = google_cloud_run_v2_service.app.name
  }
}

# CNAME record for subdomain (conditional)
resource "google_dns_record_set" "custom_domain" {
  count = local.custom_domain != "" && !local.is_apex_domain ? 1 : 0

  managed_zone = local.dns_zone_name
  name         = "${local.custom_domain}."
  project      = var.gcp_project_id
  rrdatas      = ["ghs.googlehosted.com."]
  ttl          = 300
  type         = "CNAME"
}

# A records for apex domain (Cloud Run IPs)
resource "google_dns_record_set" "apex_domain" {
  count = local.is_apex_domain ? 1 : 0

  managed_zone = local.dns_zone_name
  name         = "${local.custom_domain}."
  project      = var.gcp_project_id
  # Cloud Run apex domain IPs (documented at https://cloud.google.com/run/docs/mapping-custom-domains#dns_update)
  rrdatas = ["216.239.32.21", "216.239.34.21", "216.239.36.21", "216.239.38.21"]
  ttl     = 300
  type    = "A"
}

# AAAA records for apex domain (Cloud Run IPv6)
resource "google_dns_record_set" "apex_domain_ipv6" {
  count = local.is_apex_domain ? 1 : 0

  managed_zone = local.dns_zone_name
  name         = "${local.custom_domain}."
  project      = var.gcp_project_id
  # Cloud Run apex domain IPv6 IPs
  rrdatas = ["2001:4860:4802:32::15", "2001:4860:4802:34::15", "2001:4860:4802:36::15", "2001:4860:4802:38::15"]
  ttl     = 300
  type    = "AAAA"
}

# Scheduled Jobs

resource "google_service_account" "scheduler" {
  count = length(var.scheduled_jobs) > 0 ? 1 : 0

  account_id   = "${local.service_name}-scheduler"
  description  = "Cloud Scheduler invoker for ${local.service_name}"
  display_name = "${local.service_name} Scheduler"
  project      = var.gcp_project_id
}

resource "google_cloud_run_v2_service_iam_member" "scheduler_invoker" {
  count = length(var.scheduled_jobs) > 0 ? 1 : 0

  location = google_cloud_run_v2_service.app.location
  member   = "serviceAccount:${google_service_account.scheduler[0].email}"
  name     = google_cloud_run_v2_service.app.name
  project  = var.gcp_project_id
  role     = "roles/run.invoker"
}

resource "google_cloud_scheduler_job" "jobs" {
  for_each = { for job in var.scheduled_jobs : job.name => job }

  attempt_deadline = "320s"
  name             = "${local.service_name}-${each.value.name}"
  project          = var.gcp_project_id
  region           = var.gcp_region
  schedule         = each.value.schedule
  time_zone        = each.value.timezone

  http_target {
    body        = base64encode(each.value.body)
    http_method = each.value.method
    uri         = "${google_cloud_run_v2_service.app.uri}${each.value.path}"

    oidc_token {
      audience              = google_cloud_run_v2_service.app.uri
      service_account_email = google_service_account.scheduler[0].email
    }
  }

  retry_config {
    max_backoff_duration = "3600s"
    max_doublings        = 5
    max_retry_duration   = "0s"
    min_backoff_duration = "5s"
    retry_count          = 0
  }
}
