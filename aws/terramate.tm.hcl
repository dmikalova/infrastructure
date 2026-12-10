# AWS stacks - generate Terraform config using centralized provider versions
#
# AWS trusts the GCP service account tofu-ci (ADR 0011). The google provider
# impersonates tofu-ci, as in the GCP stacks, and asks for a Google ID token
# of tofu-ci. The aws provider trades that token for the AWS role tofu-ci.
# So CI and a person use the same path, and no AWS key is in CI.
#
# A stack that sets global.aws_static_key uses the static key in
# secrets/aws.sops.json instead. Only aws/infra/baseline sets it, and only
# until it has made the role tofu-ci.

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
      aws_account_id     = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_ACCOUNT_ID
      aws_audience       = global.aws.audience
      aws_region         = global.aws.region
      aws_role_name      = global.aws.role_name
      gcp_region         = global.gcp.region
      modules_dir        = abspath("${path.root}/${local.repo_root}/tofu/modules")
      project_id         = global.gcp.project_id
      repo_root          = terramate.stack.path.to_root
      service_account_id = global.gcp.service_account_id
    }

    tm_dynamic "data" {
      condition = !tm_try(global.aws_static_key, false)
      labels    = ["google_service_account_id_token", "aws"]

      content {
        target_audience        = local.aws_audience
        target_service_account = local.service_account_id
      }
    }

    tm_dynamic "provider" {
      condition = !tm_try(global.aws_static_key, false)
      labels    = ["aws"]

      content {
        allowed_account_ids = [local.aws_account_id]
        region              = local.aws_region

        assume_role_with_web_identity {
          role_arn           = "arn:aws:iam::${local.aws_account_id}:role/${local.aws_role_name}"
          session_name       = "tofu-${terramate.stack.id}"
          web_identity_token = data.google_service_account_id_token.aws.id_token
        }

        default_tags {
          tags = global.gcp.default_labels
        }
      }
    }

    # The static key of the IAM user dmikalova. Only the bootstrap of
    # aws/infra/baseline uses it.
    tm_dynamic "provider" {
      condition = tm_try(global.aws_static_key, false)
      labels    = ["aws"]

      content {
        access_key          = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_ACCESS_KEY_ID
        allowed_account_ids = [local.aws_account_id]
        region              = local.aws_region
        secret_key          = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_SECRET_ACCESS_KEY

        default_tags {
          tags = global.gcp.default_labels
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
