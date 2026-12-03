# AWS stacks - generate Terraform config using centralized provider versions

generate_hcl "_tofu.tf" {
  content {
    terraform {
      required_version = ">= 1.8"

      backend "gcs" {
        bucket = global.state_bucket
        prefix = "tfstate/${terramate.stack.path.relative}"
      }

      required_providers {
        aws = {
          source  = "hashicorp/aws"
          version = global.provider_versions.aws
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
      aws_region         = global.aws.region
      gcp_region         = global.gcp.region
      modules_dir        = abspath("${path.root}/${local.repo_root}/tofu/modules")
      project_id         = global.gcp.project_id
      repo_root          = terramate.stack.path.to_root
      service_account_id = global.gcp.service_account_id
    }

    # A static key of an IAM user that a person made by hand. It is the only
    # AWS credential that is not minted here. Nothing but this provider uses
    # it: the keys handed to a service are scoped and made in the stacks.
    provider "aws" {
      access_key = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_ACCESS_KEY_ID
      region     = local.aws_region
      secret_key = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_SECRET_ACCESS_KEY

      default_tags {
        tags = {
          app        = terramate.stack.path.basename
          managed-by = "tofu"
        }
      }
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
