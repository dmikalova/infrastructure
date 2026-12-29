// TERRAMATE: GENERATED AUTOMATICALLY DO NOT EDIT

terraform {
  required_version = ">= 1.8"
  backend "gcs" {
    bucket = "mklv-infrastructure-tfstate"
    prefix = "tfstate/cloudflare/keyforge-cards"
  }
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
    sops = {
      source  = "nobbs/sops"
      version = "~> 0.3"
    }
  }
}
locals {
  cloudflare_account_id = local.cloudflare_secrets.ACCOUNT_ID
  cloudflare_secrets    = provider::sops::file("${local.repo_root}/secrets/cloudflare.sops.json").data
  modules_dir           = abspath("${path.root}/${local.repo_root}/tofu/modules")
  repo_root             = "../.."
}
provider "cloudflare" {
  api_token = local.cloudflare_secrets.API_TOKEN
}
provider "sops" {
}
