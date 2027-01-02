# login Cloud Run service
#
# The accounts of keyforge.cards and mklv.tech: sign-in with Google, Discord
# or an email link at login.keyforge.cards and login.mklv.tech, and an admin
# hub for each domain at admin.keyforge.cards and admin.mklv.tech. All hosts
# are the same service. The service keeps its users and sessions in the login
# schema of the mklv database.

locals {
  app_name = "login"
  domain   = "keyforge.cards"

  # The hosts on keyforge.cards. The hosts on mklv.tech are below.
  hosts = toset(["login", "admin"])

  # The login host and the admin hub of the second domain (login ADR 0008).
  mklv_domain     = "mklv.tech"
  mklv_hosts      = toset(["login", "admin"])
  mklv_host       = "login.${local.mklv_domain}"
  mklv_admin_host = "admin.${local.mklv_domain}"

  aws_secrets     = provider::sops::file("${local.repo_root}/secrets/aws.sops.json").data
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
  gcp_secrets     = provider::sops::file("${local.repo_root}/secrets/gcp.sops.json").data
  login_secrets   = provider::sops::file("${local.repo_root}/secrets/login.sops.json").data

  # The send-only role that aws/apps/login makes. It trusts the service
  # account of this service, so it comes after this stack: the ARN is built
  # here, not read from that stack (ADR 0012).
  ses_role_arn = "arn:aws:iam::${local.aws_secrets.AWS_ACCOUNT_ID}:role/service/login-ses"

  # The SNS topics that the hook accepts. aws/apps/login makes them and
  # subscribes the hook after this stack (the support inbox).
  sns_topic_arns = join(",", [
    for name in ["support-inbox", "ses-login-events"] :
    "arn:aws:sns:us-west-2:${local.aws_secrets.AWS_ACCOUNT_ID}:${name}"
  ])

  # The sites that post their feedback to the admin inbox (login ADR 0003).
  # The hook takes the Google ID token of the Cloud Run service account of
  # each site. The cloud-run-app module names it <app>-run.
  feedback_apps = [
    "keyforge-bingo",
    "keyforge-cards",
    "keyforge-chains",
    "keyforge-codex",
    "keyforge-decks",
    "keyforge-gallery",
    "keyforge-learn",
    "keyforge-wordle",
  ]
  inbox_senders = join(",", [
    for app in local.feedback_apps : "${app}-run@${local.project_id}.iam.gserviceaccount.com"
  ])
}

# Database

module "supabase_config" {
  source = "${local.modules_dir}/supabase/config"

  project_id  = local.project_id
  secret_name = "supabase-mklv"
}

# Session pooler (port 5432): IPv4 + prepared statements - required for Terraform DDL
# Transaction pooler (port 6543): IPv4, no prepared statements - used for app runtime
provider "postgresql" {
  connect_timeout = 15
  database        = module.supabase_config.values.db_name
  host            = module.supabase_config.values.db_session_host
  password        = module.supabase_config.values.db_password
  port            = tonumber(module.supabase_config.values.db_session_port)
  scheme          = "postgres"
  superuser       = false
  username        = module.supabase_config.values.db_user
}

# Create app-specific database with credentials stored in Secret Manager
module "app_database" {
  source = "${local.modules_dir}/supabase/app-database"

  app_name             = local.app_name
  supabase_project_ref = module.supabase_config.values.project_ref
  supabase_region      = module.supabase_config.values.region
}

# Secrets

# The key encryption key seals the access token signing keys in the
# database, and the sign-in flow cookies. No person chose it, so tofu makes
# it (ADR 0002).
resource "random_password" "kek" {
  length  = 64
  special = false
}

# Service secret
#
# The other keyforge.cards services send this bearer secret to the login
# service API, such as the lookup of the user of a Discord account. No person
# chose it, so tofu makes it. The keyforge-codex stack reads it from the
# login-service secret.

resource "random_password" "service_secret" {
  length  = 48
  special = false
}

module "service_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "${local.app_name}-service"
  data = {
    LOGIN_SERVICE_SECRET = random_password.service_secret.result
  }
}

# Cloud Run
#
# The custom domains are below, not in the module, because the service has
# more than one host.

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region

  env_vars = {
    # The sites that keep account data. The service exports and deletes
    # that data with the account (login ADR 0004).
    ACCOUNT_DATA_SITES = "decks=https://decks.keyforge.cards,codex=https://codex.keyforge.cards,tasks=https://tasks.mklv.tech"
    INBOX_SENDERS      = local.inbox_senders

    # Turns on the second domain. The Google and Discord clients need the
    # redirect URIs of this host first (login docs/setup.md).
    MKLV_BASE_URL = "https://${local.mklv_host}"

    # Turns on the admin hub of the second domain. A login version without
    # the hub ignores it.
    MKLV_ADMIN_HOST = local.mklv_admin_host

    # Turns on the email sign-in of the second domain. aws/apps/login makes
    # the sender.
    MKLV_MAIL_FROM = "mklv.tech <login@mail.mklv.tech>"
  }

  secrets = {
    # CI reads the session URL to apply db/schema.hcl. The app uses the
    # transaction pooler.
    DATABASE_URL_SESSION     = module.app_database.database_url_session
    DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction

    KEY_ENCRYPTION_KEY = random_password.kek.result

    # The bearer secret of the service API for the other services.
    SERVICE_SECRET = random_password.service_secret.result

    # The client is in the project keyforge-cards-auth (ADR 0013).
    GOOGLE_CLIENT_ID      = local.gcp_secrets.KEYFORGE_CARDS_OAUTH_CLIENT_ID
    GOOGLE_CLIENT_SECRET  = local.gcp_secrets.KEYFORGE_CARDS_OAUTH_CLIENT_SECRET
    DISCORD_CLIENT_ID     = local.discord_secrets.LOGIN_DISCORD_CLIENT_ID
    DISCORD_CLIENT_SECRET = local.discord_secrets.LOGIN_DISCORD_CLIENT_SECRET
    DISCORD_BOT_TOKEN     = local.discord_secrets.KEYFORGE_BOT_TOKEN
    SES_ROLE_ARN          = local.ses_role_arn

    # The user IDs of the admins, comma-separated.
    ADMIN_USER_IDS = local.login_secrets.ADMIN_USER_IDS

    # The admin inbox: SNS posts the support email to the hook. The hook
    # stores it and posts a short notice with a link to Discord.
    SNS_TOPIC_ARNS    = local.sns_topic_arns
    INBOX_WEBHOOK_URL = local.discord_secrets.FEEDBACK_WEBHOOK_URL
  }
}

# Domain mappings

moved {
  from = google_cloud_run_domain_mapping.additional["keyforge.cards"]
  to   = google_cloud_run_domain_mapping.host["login"]
}

moved {
  from = google_dns_record_set.additional["keyforge.cards"]
  to   = google_dns_record_set.host["login"]
}

resource "google_cloud_run_domain_mapping" "host" {
  for_each = local.hosts

  location = local.gcp_region
  name     = "${each.value}.${local.domain}"
  project  = local.project_id

  metadata {
    namespace = local.project_id
  }

  spec {
    route_name = module.cloud_run.service_name
  }
}

resource "google_dns_record_set" "host" {
  for_each = local.hosts

  managed_zone = replace(local.domain, ".", "-")
  name         = "${each.value}.${local.domain}."
  project      = local.project_id
  rrdatas      = ["ghs.googlehosted.com."]
  ttl          = 300
  type         = "CNAME"
}

# The second domain has its own resources, so the addresses of the
# keyforge.cards hosts stay as they are.

moved {
  from = google_cloud_run_domain_mapping.mklv
  to   = google_cloud_run_domain_mapping.mklv["login"]
}

moved {
  from = google_dns_record_set.mklv
  to   = google_dns_record_set.mklv["login"]
}

resource "google_cloud_run_domain_mapping" "mklv" {
  for_each = local.mklv_hosts

  location = local.gcp_region
  name     = "${each.value}.${local.mklv_domain}"
  project  = local.project_id

  metadata {
    namespace = local.project_id
  }

  spec {
    route_name = module.cloud_run.service_name
  }
}

resource "google_dns_record_set" "mklv" {
  for_each = local.mklv_hosts

  managed_zone = replace(local.mklv_domain, ".", "-")
  name         = "${each.value}.${local.mklv_domain}."
  project      = local.project_id
  rrdatas      = ["ghs.googlehosted.com."]
  ttl          = 300
  type         = "CNAME"
}
