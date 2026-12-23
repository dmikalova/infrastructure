terraform {
  required_providers {
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.0"
    }
  }
}

locals {
  instance_name         = "${var.app_name}-${var.role_name}"
  service_account_email = "${var.app_name}-run@${var.gcp_project_id}.iam.gserviceaccount.com"
}

# Cloud Run Instance

# A new replace_key replaces the instance. An instance can get stuck so that
# each update answers 500, and only a new instance works again.
resource "terraform_data" "replace" {
  input = var.replace_key
}

resource "google_cloud_run_v2_instance" "app" {
  provider = google-beta

  default_uri_disabled = true
  deletion_policy      = var.deletion_protection ? "PREVENT" : "DELETE"
  ingress              = "INGRESS_TRAFFIC_INTERNAL_ONLY"
  # Cloud Run instances are GA. A BETA value makes each apply try a downgrade,
  # which hangs for 20 minutes and fails with an Error 500.
  launch_stage    = "GA"
  location        = var.gcp_region
  name            = local.instance_name
  project         = var.gcp_project_id
  service_account = local.service_account_email

  # A run stops after 7 days. ALWAYS starts it again, and also after a crash.
  restart_policy = "ALWAYS"

  # Apps read their config once at boot. Naming the config version here makes
  # a secret change an instance change, so the instance restarts on the new
  # config.
  annotations = var.config_secret_version != null ? {
    "mklv.tech/config-version" = var.config_secret_version
  } : {}

  # CI deploys the image to every workload with the label app=<app_name>
  # (ADR 0011).
  labels = {
    app = var.app_name
  }

  containers {
    image = "us-docker.pkg.dev/cloudrun/container/hello"

    env {
      name  = "BUCKET_NAME"
      value = "mklv-${var.app_name}"
    }

    env {
      name  = "MODE"
      value = var.role_name
    }

    dynamic "env" {
      for_each = var.env_vars
      content {
        name  = env.key
        value = env.value
      }
    }

    ports {
      container_port = 8080
    }

    resources {
      limits = {
        cpu    = var.cpu
        memory = var.memory
      }
    }

    startup_probe {
      failure_threshold = 3
      period_seconds    = 10
      timeout_seconds   = 5

      tcp_socket {
        port = 8080
      }
    }

    dynamic "volume_mounts" {
      for_each = var.config_secret_id != null ? [1] : []
      content {
        mount_path = "/secrets"
        name       = "app-config"
      }
    }
  }

  dynamic "volumes" {
    for_each = var.config_secret_id != null ? [1] : []
    content {
      name = "app-config"

      secret {
        secret = var.config_secret_id

        items {
          path    = "config.json"
          version = "latest"
        }
      }
    }
  }

  # CI owns the image (ADR 0005).
  lifecycle {
    replace_triggered_by = [terraform_data.replace]

    ignore_changes = [
      client,
      client_version,
      containers[0].image,
    ]
  }
}
