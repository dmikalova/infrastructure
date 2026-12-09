# Cloud Run App Module
#
# Creates a Cloud Run service with:
# - Service account with Secret Manager access
# - App secrets stored as JSON, mounted at /secrets/config.json
# - Public access, or a private service that only the invokers can call
# - GitHub Actions deploy permission
# - GCS bucket for app storage
# - Optional public GCS bucket for assets that anyone may read
# - startup_cpu_boost for faster cold starts
# - warm label for centralized warming
# - app=<app_name> label, which CI uses to find the services of the app
#
# An app with more than one service calls the module once per service. The
# main service keeps the defaults. An extra service sets service_name to
# <app_name>-<role> and create_shared = false (ADR 0011).

variable "app_name" {
  description = "Application name (used for service and service account naming)"
  type        = string
}

variable "create_shared" {
  description = "Whether to create the service account and the bucket of the app. An extra service of the app sets false and uses the ones of the main service. It cannot have secrets or a public bucket."
  type        = bool
  default     = true
}

variable "invokers" {
  description = "Service account emails that may call the service (roles/run.invoker)"
  type        = list(string)
  default     = []
}

variable "public" {
  description = "Whether anyone may call the service. False makes a private service that only the invokers can call."
  type        = bool
  default     = true
}

variable "service_name" {
  description = "Cloud Run service name. Defaults to app_name. An extra service of the app uses <app_name>-<role>."
  type        = string
  default     = null
}

variable "bucket_lifecycle_rules" {
  description = "Lifecycle rules for GCS bucket. Each rule applies to objects with the specified prefix."
  type = list(object({
    prefix   = string # Object name prefix (e.g., 'traces/')
    age_days = number # Delete objects older than this many days
  }))
  default = []
}

# A rename of an app replaces its service. Turn the protection off in one apply,
# and then rename it in the next.
variable "bucket_soft_delete" {
  description = "Keep deleted objects of the bucket for the default soft delete time. False turns soft delete off, for a bucket of derived data that a build can make again."
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Whether Terraform refuses to destroy the Cloud Run service"
  type        = bool
  default     = true
}

variable "domain" {
  description = "Parent domain for the app. When set, creates a domain mapping and DNS record. Use subdomain to customize the prefix, or set subdomain=\"\" for apex domain."
  type        = string
  default     = ""
}

variable "env_vars" {
  description = "Non-sensitive environment variables for Cloud Run container"
  type        = map(string)
  default     = {}
}

variable "gcp_project_id" {
  description = "GCP project ID"
  type        = string
}

variable "gcp_region" {
  description = "GCP region for Cloud Run"
  type        = string
}

# Most services fit in 512Mi. A service that holds a large index in memory needs
# more. Cloud Run allows up to 4Gi with one CPU.
variable "memory" {
  description = "Memory limit of the main container, for example 512Mi or 2Gi"
  type        = string
  default     = "512Mi"
}

# Uniform bucket-level access makes access all-or-nothing per bucket. An allUsers
# grant cannot carry an IAM condition, so one prefix of the private bucket
# cannot be made public. Public assets get their own bucket instead.
variable "public_bucket_enabled" {
  description = "Whether to create a second bucket, mklv-<app_name>-public, that anyone may read"
  type        = bool
  default     = false
}

variable "scheduled_jobs" {
  description = "Cloud Scheduler jobs to invoke the Cloud Run service"
  type = list(object({
    name     = string                   # Job name
    schedule = string                   # Cron expression
    path     = string                   # HTTP path to invoke
    method   = optional(string, "POST") # HTTP method
    body     = optional(string, "")     # Request body
    timezone = optional(string, "UTC")  # Timezone for schedule
  }))
  default = []
}

variable "secrets" {
  description = "All secrets for this app as a map of env_name to value. Stored as one JSON Secret Manager secret and mounted at /secrets/config.json."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "sidecars" {
  description = "Sidecar containers to run alongside the main app container. Sidecars communicate via localhost, not exposed ports."
  type = list(object({
    name    = string                    # Container name
    image   = string                    # Container image
    cpu     = optional(string, "1")     # CPU limit
    memory  = optional(string, "512Mi") # Memory limit
    command = optional(list(string))    # Container entrypoint
    args    = optional(list(string))    # Container arguments
    env     = optional(map(string), {}) # Environment variables
  }))
  default = []
}

variable "subdomain" {
  description = "Subdomain prefix for domain mapping. Defaults to app_name. Set to empty string for apex domain (e.g., mklv.tech instead of app.mklv.tech)."
  type        = string
  default     = null
}

variable "warm" {
  description = "Whether to include this service in centralized warming (adds warm=true label)"
  type        = bool
  default     = true
}

# The public services can take two. A service holding a SQLite database
# replicated by litestream must be pinned to one, because litestream assumes a
# single writer and a second instance corrupts the replica.
variable "max_instance_count" {
  description = "Maximum Cloud Run instances. Set to 1 for any service with a single-writer datastore."
  type        = number
  default     = 2
}
