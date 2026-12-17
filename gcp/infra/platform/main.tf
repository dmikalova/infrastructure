# GCP Platform Infrastructure
#
# Shared infrastructure for apps: container registry, domains, etc.

# Artifact Registry caches
#
# Cloud Run pulls the app images from GHCR, and the CI builds pull base images
# from Docker Hub and MCR, through these caches. Each cache has the standard
# cleanup policy of the module: 14 days, and the 5 newest images of each
# package always stay. GHCR keeps every image, so a deleted cache entry comes
# back on the next pull.

data "google_project" "main" {
  project_id = local.project_id
}

locals {
  cloud_run_agent = "serviceAccount:service-${data.google_project.main.number}@serverless-robot-prod.iam.gserviceaccount.com"
  deploy_sa       = "serviceAccount:github-actions-deploy@${local.project_id}.iam.gserviceaccount.com"
}

module "ghcr" {
  source = "${local.modules_dir}/gcp/artifact-registry-cache"

  description    = "Remote repository proxying GitHub Container Registry"
  gcp_region     = local.gcp_region
  project_id     = local.project_id
  reader_members = [local.cloud_run_agent, local.deploy_sa]
  repository_id  = "ghcr"
  upstream_url   = "https://ghcr.io"
}

module "dockerhub" {
  source = "${local.modules_dir}/gcp/artifact-registry-cache"

  description       = "Remote repository caching Docker Hub"
  gcp_region        = local.gcp_region
  project_id        = local.project_id
  public_repository = "DOCKER_HUB"
  reader_members    = [local.deploy_sa]
  repository_id     = "dockerhub"
}

module "mcr" {
  source = "${local.modules_dir}/gcp/artifact-registry-cache"

  description    = "Remote repository proxying Microsoft Container Registry"
  gcp_region     = local.gcp_region
  project_id     = local.project_id
  reader_members = [local.cloud_run_agent, local.deploy_sa]
  repository_id  = "mcr"
  upstream_url   = "https://mcr.microsoft.com"
}

# The caches moved into the module. Keep these until the move is applied.

moved {
  from = google_artifact_registry_repository.ghcr
  to   = module.ghcr.google_artifact_registry_repository.main
}

moved {
  from = google_artifact_registry_repository.dockerhub
  to   = module.dockerhub.google_artifact_registry_repository.main
}

moved {
  from = google_artifact_registry_repository.mcr
  to   = module.mcr.google_artifact_registry_repository.main
}

moved {
  from = google_artifact_registry_repository_iam_member.ghcr_cloudrun
  to   = module.ghcr.google_artifact_registry_repository_iam_member.readers["serviceAccount:service-443065563587@serverless-robot-prod.iam.gserviceaccount.com"]
}

moved {
  from = google_artifact_registry_repository_iam_member.ghcr_deploy
  to   = module.ghcr.google_artifact_registry_repository_iam_member.readers["serviceAccount:github-actions-deploy@mklv-infrastructure.iam.gserviceaccount.com"]
}

moved {
  from = google_artifact_registry_repository_iam_member.dockerhub_deploy
  to   = module.dockerhub.google_artifact_registry_repository_iam_member.readers["serviceAccount:github-actions-deploy@mklv-infrastructure.iam.gserviceaccount.com"]
}

moved {
  from = google_artifact_registry_repository_iam_member.mcr_cloudrun
  to   = module.mcr.google_artifact_registry_repository_iam_member.readers["serviceAccount:service-443065563587@serverless-robot-prod.iam.gserviceaccount.com"]
}

moved {
  from = google_artifact_registry_repository_iam_member.mcr_deploy
  to   = module.mcr.google_artifact_registry_repository_iam_member.readers["serviceAccount:github-actions-deploy@mklv-infrastructure.iam.gserviceaccount.com"]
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
