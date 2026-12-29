# Cloudflare stacks - generate Terraform config using centralized provider versions

generate_hcl "_tofu.tf" {
  content {
    terraform {
      required_version = ">= 1.8"

      backend "gcs" {
        bucket = global.state_bucket
        prefix = "tfstate/${terramate.stack.path.relative}"
      }

      required_providers {
        cloudflare = {
          source  = "cloudflare/cloudflare"
          version = global.provider_versions.cloudflare
        }
        sops = {
          source  = "nobbs/sops"
          version = global.provider_versions.sops
        }
      }
    }

    locals {
      cloudflare_account_id = local.cloudflare_secrets.ACCOUNT_ID
      cloudflare_secrets    = provider::sops::file("${local.repo_root}/secrets/cloudflare.sops.json").data
      modules_dir           = abspath("${path.root}/${local.repo_root}/tofu/modules")
      repo_root             = terramate.stack.path.to_root
    }

    provider "cloudflare" {
      api_token = local.cloudflare_secrets.API_TOKEN
    }

    provider "sops" {}
  }
}
