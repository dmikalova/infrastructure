# Tailscale stacks - generate Terraform config using centralized provider versions

generate_hcl "_tofu.tf" {
  content {
    terraform {
      required_version = ">= 1.8"

      backend "gcs" {
        bucket = global.state_bucket
        prefix = "tfstate/${terramate.stack.path.relative}"
      }

      required_providers {
        google = {
          source  = "hashicorp/google"
          version = global.provider_versions.google
        }
        sops = {
          source  = "nobbs/sops"
          version = global.provider_versions.sops
        }
        tailscale = {
          source  = "tailscale/tailscale"
          version = global.provider_versions.tailscale
        }
      }
    }

    locals {
      gcp_region         = global.gcp.region
      modules_dir        = abspath("${path.root}/${local.repo_root}/tofu/modules")
      project_id         = global.gcp.project_id
      repo_root          = terramate.stack.path.to_root
      service_account_id = global.gcp.service_account_id
    }

    provider "google" {
      default_labels              = global.gcp.default_labels
      impersonate_service_account = local.service_account_id
      project                     = local.project_id
      region                      = local.gcp_region
    }

    # This client is created by hand, not by this stack: a credential that
    # manages the tailnet cannot be issued by the tailnet config it manages.
    provider "tailscale" {
      oauth_client_id     = provider::sops::file("${local.repo_root}/secrets/tailscale.sops.json").data.TAILSCALE_OAUTH_CLIENT_ID
      oauth_client_secret = provider::sops::file("${local.repo_root}/secrets/tailscale.sops.json").data.TAILSCALE_OAUTH_CLIENT_SECRET
      scopes              = ["all"]
    }

    provider "sops" {}
  }
}
