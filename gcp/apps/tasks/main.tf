# tasks Cloud Run service
#
# App-specific configuration using the cloud-run-app module.

locals {
  app_name = "tasks"
}

# Database

module "supabase_config" {
  source = "${local.modules_dir}/supabase/config"

  project_id  = local.project_id
  secret_name = "supabase-mklv"
}

# Configure postgresql provider with session pooler
# Session pooler (port 5432): IPv4 + prepared statements - required for Terraform DDL
# Transaction pooler (port 6543): IPv4, no prepared statements - used for app runtimeprovider "postgresql" {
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

module "app_database" {
  source = "${local.modules_dir}/supabase/app-database"

  app_name             = local.app_name
  supabase_project_ref = module.supabase_config.values.project_ref
  supabase_region      = module.supabase_config.values.region
}

# API tokens
#
# The agent token reads and changes the projects that agents can see. The owner
# token also reaches the personal projects (tasks ADR 0002). No person chose
# them, so tofu makes them. den gives the agent token to the Paseo containers.
# Only the user holds the owner token: read it from the tasks-owner secret.

resource "random_password" "agent_token" {
  length  = 48
  special = false
}

resource "random_password" "owner_token" {
  length  = 48
  special = false
}

module "agent_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "${local.app_name}-agent"
  data = {
    TASKS_AGENT_TOKEN = random_password.agent_token.result
  }
}

module "owner_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "${local.app_name}-owner"
  data = {
    TASKS_OWNER_TOKEN = random_password.owner_token.result
  }
}

# Cloud Run

module "cloud_run" {
  source = "${local.modules_dir}/gcp/cloud-run-app"

  app_name       = local.app_name
  domain         = "mklv.tech"
  gcp_project_id = local.project_id
  gcp_region     = local.gcp_region

  secrets = {
    # CI reads the session URL to apply db/schema.hcl. The app uses the
    # transaction pooler.
    DATABASE_URL_SESSION     = module.app_database.database_url_session
    DATABASE_URL_TRANSACTION = module.app_database.database_url_transaction
    TASKS_AGENT_TOKEN        = random_password.agent_token.result
    TASKS_OWNER_TOKEN        = random_password.owner_token.result
  }
}
