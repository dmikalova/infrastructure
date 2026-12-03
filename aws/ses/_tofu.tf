// TERRAMATE: GENERATED AUTOMATICALLY DO NOT EDIT

terraform {
  required_version = ">= 1.8"
  backend "gcs" {
    bucket = "mklv-infrastructure-tfstate"
    prefix = "tfstate/aws/ses"
  }
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    sops = {
      source  = "nobbs/sops"
      version = "~> 0.3"
    }
  }
}
locals {
  aws_region         = "us-west-2"
  gcp_region         = "us-west1"
  modules_dir        = abspath("${path.root}/${local.repo_root}/tofu/modules")
  project_id         = "mklv-infrastructure"
  repo_root          = "../.."
  service_account_id = "tofu-ci@mklv-infrastructure.iam.gserviceaccount.com"
}
provider "aws" {
  access_key = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_ACCESS_KEY_ID
  region     = local.aws_region
  secret_key = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data.AWS_SECRET_ACCESS_KEY
  default_tags {
    tags = {
      app        = "ses"
      managed-by = "tofu"
    }
  }
}
provider "google" {
  default_labels = {
    app        = "ses"
    managed-by = "tofu"
  }
  impersonate_service_account = local.service_account_id
  project                     = local.project_id
  region                      = local.gcp_region
}
provider "sops" {
}
