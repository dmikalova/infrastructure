# Artifact Registry Cache
#
# A remote Docker repository that caches an upstream registry, with the
# standard cleanup policy. A cache refetches a deleted image from the upstream
# on the next pull, so the policy can be short. Cloud Run pulls an image at a
# deploy and at a scale-out. The upstream must keep every image that a
# serving revision names: the cache is not the only copy.

resource "google_artifact_registry_repository" "main" {
  cleanup_policy_dry_run = false
  description            = var.description
  format                 = "DOCKER"
  location               = var.gcp_region
  mode                   = "REMOTE_REPOSITORY"
  project                = var.project_id
  repository_id          = var.repository_id

  remote_repository_config {
    docker_repository {
      public_repository = var.public_repository

      dynamic "custom_repository" {
        for_each = var.upstream_url != null ? [var.upstream_url] : []
        content {
          uri = custom_repository.value
        }
      }
    }
  }

  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"

    condition {
      older_than = "${var.cache_days * 86400}s"
      tag_state  = "ANY"
    }
  }

  # A KEEP policy wins over a DELETE policy, so the newest images of each
  # package stay even when they are old.
  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"

    most_recent_versions {
      keep_count = var.keep_count
    }
  }
}

resource "google_artifact_registry_repository_iam_member" "readers" {
  for_each = toset(var.reader_members)

  location   = google_artifact_registry_repository.main.location
  member     = each.value
  project    = var.project_id
  repository = google_artifact_registry_repository.main.name
  role       = "roles/artifactregistry.reader"
}
