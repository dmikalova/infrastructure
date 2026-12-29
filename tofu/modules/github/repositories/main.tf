# GitHub repositories module
# Creates and manages GitHub repositories for a single owner

terraform {
  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }
}

locals {
  # GitHub refuses a change to the settings of an archived repository.
  live_repositories = { for name, repo in var.repositories : name => repo if !repo.archived }
}

data "github_user" "owner" {
  username = var.owner
}

resource "github_repository" "repos" {
  for_each = var.repositories

  archived         = each.value.archived
  name             = each.key
  description      = each.value.description
  license_template = "apache-2.0"
  topics           = sort(distinct(concat(each.value.topics, each.value.conform ? ["mklv-conform"] : [])))
  visibility       = each.value.visibility

  # Standard settings for all repos
  has_issues      = each.value.has_issues
  has_discussions = false
  has_projects    = false
  has_wiki        = false

  # Delete the head branch after a pull request merges.
  delete_branch_on_merge = true

  # Prevent accidental deletion
  archive_on_destroy = true

  lifecycle {
    prevent_destroy = true
  }
}

# Keep the alerts. Renovate reads them and opens the security PRs.
resource "github_repository_vulnerability_alerts" "repos" {
  for_each = local.live_repositories

  repository = github_repository.repos[each.key].name
  enabled    = true
}

# Renovate owns all dependency PRs, so Dependabot opens none.
resource "github_repository_dependabot_security_updates" "repos" {
  for_each = local.live_repositories

  repository = github_repository.repos[each.key].name
  enabled    = false
}

resource "github_repository_ruleset" "main" {
  for_each = local.live_repositories

  enforcement = "active"
  name        = "main"
  repository  = github_repository.repos[each.key].name
  target      = "branch"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion            = true
    non_fast_forward    = true
    required_signatures = true
  }
}
