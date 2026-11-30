# Backblaze stacks - generate Terraform config using centralized provider versions

generate_hcl "_tofu.tf" {
  content {
    terraform {
      required_version = ">= 1.8"

      backend "gcs" {
        bucket = global.state_bucket
        prefix = "tfstate/${terramate.stack.path.relative}"
      }

      required_providers {
        b2 = {
          source  = "Backblaze/b2"
          version = global.provider_versions.b2
        }
        google = {
          source  = "hashicorp/google"
          version = global.provider_versions.google
        }
        sops = {
          source  = "nobbs/sops"
          version = global.provider_versions.sops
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

    # The master key, created by hand in the Backblaze dashboard. It is the only
    # Backblaze credential that is not minted here, and nothing but this provider
    # ever uses it: the keys handed to a host are bucket-scoped and made below.
    provider "b2" {
      application_key    = provider::sops::file("${local.repo_root}/secrets/backblaze.sops.json").data.MASTER_APPLICATION_KEY
      application_key_id = provider::sops::file("${local.repo_root}/secrets/backblaze.sops.json").data.MASTER_APPLICATION_KEY_ID
    }

    provider "google" {
      default_labels              = global.gcp.default_labels
      impersonate_service_account = local.service_account_id
      project                     = local.project_id
      region                      = local.gcp_region
    }

    provider "sops" {}
  }
}
