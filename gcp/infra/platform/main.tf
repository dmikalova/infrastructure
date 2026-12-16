# GCP Platform Infrastructure
#
# Shared infrastructure for apps: container registry, domains, etc.

# Artifact Registry cleanup: keep images from last 3 months OR last 50 (whichever is more)
locals {
  artifact_cleanup_policies = [
    {
      id     = "keep-recent-3-months"
      action = "KEEP"
      condition = {
        newer_than = "7776000s" # 90 days
      }
      most_recent_versions = null
    },
    {
      id        = "keep-last-50"
      action    = "KEEP"
      condition = null
      most_recent_versions = {
        keep_count = 50
      }
    },
    {
      id     = "delete-old"
      action = "DELETE"
      condition = {
        older_than = "7776000s" # 90 days
      }
      most_recent_versions = null
    },
  ]
}

# Artifact Registry - remote repository proxying GitHub Container Registry
# Allows Cloud Run to pull images from GHCR through Artifact Registry
resource "google_artifact_registry_repository" "ghcr" {
  description   = "Remote repository proxying GitHub Container Registry"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  location      = local.gcp_region
  project       = local.project_id
  repository_id = "ghcr"

  remote_repository_config {
    docker_repository {
      custom_repository {
        uri = "https://ghcr.io"
      }
    }
  }

  dynamic "cleanup_policies" {
    for_each = local.artifact_cleanup_policies
    content {
      id     = cleanup_policies.value.id
      action = cleanup_policies.value.action

      dynamic "condition" {
        for_each = cleanup_policies.value.condition != null ? [cleanup_policies.value.condition] : []
        content {
          newer_than = try(condition.value.newer_than, null)
          older_than = try(condition.value.older_than, null)
        }
      }

      dynamic "most_recent_versions" {
        for_each = cleanup_policies.value.most_recent_versions != null ? [cleanup_policies.value.most_recent_versions] : []
        content {
          keep_count = most_recent_versions.value.keep_count
        }
      }
    }
  }
}

# Grant Cloud Run default service agent access to pull from Artifact Registry
# This allows any Cloud Run service in the project to pull images
data "google_project" "main" {
  project_id = local.project_id
}

resource "google_artifact_registry_repository_iam_member" "ghcr_cloudrun" {
  location   = google_artifact_registry_repository.ghcr.location
  member     = "serviceAccount:service-${data.google_project.main.number}@serverless-robot-prod.iam.gserviceaccount.com"
  project    = local.project_id
  repository = google_artifact_registry_repository.ghcr.name
  role       = "roles/artifactregistry.reader"
}

# Grant GitHub Actions deploy SA access to pull images for deployment
resource "google_artifact_registry_repository_iam_member" "ghcr_deploy" {
  location   = google_artifact_registry_repository.ghcr.location
  member     = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
  project    = local.project_id
  repository = google_artifact_registry_repository.ghcr.name
  role       = "roles/artifactregistry.reader"
}

# A cache refetches what it deleted, so it keeps nothing for long.
locals {
  cache_cleanup_policies = [
    {
      id     = "delete-old"
      action = "DELETE"
      condition = {
        older_than = "2592000s" # 30 days
      }
      most_recent_versions = null
    },
  ]
}

# Artifact Registry - remote repository caching Docker Hub
# The CI image builds pull base images such as golang through it, so that
# Docker Hub rate limits on the shared runners do not fail a deploy.
resource "google_artifact_registry_repository" "dockerhub" {
  description   = "Remote repository caching Docker Hub"
  format        = "DOCKER"
  location      = local.gcp_region
  mode          = "REMOTE_REPOSITORY"
  project       = local.project_id
  repository_id = "dockerhub"

  remote_repository_config {
    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }

  dynamic "cleanup_policies" {
    for_each = local.cache_cleanup_policies
    content {
      id     = cleanup_policies.value.id
      action = cleanup_policies.value.action

      dynamic "condition" {
        for_each = cleanup_policies.value.condition != null ? [cleanup_policies.value.condition] : []
        content {
          newer_than = try(condition.value.newer_than, null)
          older_than = try(condition.value.older_than, null)
        }
      }

      dynamic "most_recent_versions" {
        for_each = cleanup_policies.value.most_recent_versions != null ? [cleanup_policies.value.most_recent_versions] : []
        content {
          keep_count = most_recent_versions.value.keep_count
        }
      }
    }
  }
}

# Grant GitHub Actions deploy SA access to pull base images in the builds
resource "google_artifact_registry_repository_iam_member" "dockerhub_deploy" {
  location   = google_artifact_registry_repository.dockerhub.location
  member     = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
  project    = local.project_id
  repository = google_artifact_registry_repository.dockerhub.name
  role       = "roles/artifactregistry.reader"
}

# Artifact Registry - remote repository proxying Microsoft Container Registry
# Allows Cloud Run to pull images like Playwright from MCR
resource "google_artifact_registry_repository" "mcr" {
  description   = "Remote repository proxying Microsoft Container Registry"
  format        = "DOCKER"
  location      = local.gcp_region
  mode          = "REMOTE_REPOSITORY"
  project       = local.project_id
  repository_id = "mcr"

  remote_repository_config {
    docker_repository {
      custom_repository {
        uri = "https://mcr.microsoft.com"
      }
    }
  }

  dynamic "cleanup_policies" {
    for_each = local.artifact_cleanup_policies
    content {
      id     = cleanup_policies.value.id
      action = cleanup_policies.value.action

      dynamic "condition" {
        for_each = cleanup_policies.value.condition != null ? [cleanup_policies.value.condition] : []
        content {
          newer_than = try(condition.value.newer_than, null)
          older_than = try(condition.value.older_than, null)
        }
      }

      dynamic "most_recent_versions" {
        for_each = cleanup_policies.value.most_recent_versions != null ? [cleanup_policies.value.most_recent_versions] : []
        content {
          keep_count = most_recent_versions.value.keep_count
        }
      }
    }
  }
}

resource "google_artifact_registry_repository_iam_member" "mcr_cloudrun" {
  location   = google_artifact_registry_repository.mcr.location
  member     = "serviceAccount:service-${data.google_project.main.number}@serverless-robot-prod.iam.gserviceaccount.com"
  project    = local.project_id
  repository = google_artifact_registry_repository.mcr.name
  role       = "roles/artifactregistry.reader"
}

# Grant GitHub Actions deploy SA access to pull MCR images for deployment
resource "google_artifact_registry_repository_iam_member" "mcr_deploy" {
  location   = google_artifact_registry_repository.mcr.location
  member     = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
  project    = local.project_id
  repository = google_artifact_registry_repository.mcr.name
  role       = "roles/artifactregistry.reader"
}

# Discord webhooks for deploy and conformance notifications
#
# Every project's cicd workflow posts deploy results to #deploys, and the
# weekly project-standards conformance bot posts its run summary to
# #maintenance. Both read the webhook URLs through WIF as the deploy SA.

locals {
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}

# One secret, keyed exactly like discord.sops.json, because both webhooks have
# the same reader and the grant is per secret.
module "discord_webhooks" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "discord"
  data       = local.discord_secrets
}

resource "google_secret_manager_secret_iam_member" "discord_webhooks_deploy" {
  member    = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = module.discord_webhooks.secret_id
}

# PageSpeed key for the weekly scores
#
# The project-standards pagespeed workflow scores the public pages each week
# as the deploy SA. The baseline stack makes the key and the secret. The key
# can call only the PageSpeed Insights API.

resource "google_secret_manager_secret_iam_member" "pagespeed_deploy" {
  member    = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = "pagespeed"
}

# GitHub token for automation
#
# The same full-permission token the github Terramate stacks use (SOPS
# GITHUB_TOKEN), synced for project-standards' weekly conformance workflow,
# which checks out and commits to repos with it. Only project-standards may
# read it: access is granted to that repository's own federated identity, not
# a service account other repos can impersonate. infrastructure already
# decrypts it from SOPS.

locals {
  github_secrets  = provider::sops::file("${local.repo_root}/secrets/github.sops.json").data
  github_wif_pool = "projects/${data.google_project.main.number}/locations/global/workloadIdentityPools/github"
}

module "github_token" {
  source = "${local.modules_dir}/gcp/secret-manager-secret"

  project_id = local.project_id
  secrets = {
    "github-token" = local.github_secrets.GITHUB_TOKEN
  }
}

resource "google_secret_manager_secret_iam_member" "github_token_project_standards" {
  for_each = module.github_token.secrets

  member    = "principalSet://iam.googleapis.com/${local.github_wif_pool}/attribute.repository/dmikalova/project-standards"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = each.value.secret_id
}
