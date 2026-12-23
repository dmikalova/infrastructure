# Cloud Run Instance Module
#
# Creates a Cloud Run instance (Preview): one container that runs all the
# time, with no autoscaling and no public URL. Use it for a process that only
# makes outbound connections, such as a Discord Gateway bot.
#
# The instance is an extra workload of an app (ADR 0011). It has the name
# <app_name>-<role_name> and the label app=<app_name>, so CI deploys the
# image of the app to it. It runs as the service account of the main service
# of the app and can mount the config secret of the main service.
#
# The container must listen on port 8080. The startup probe opens a TCP
# connection to that port.

variable "app_name" {
  description = "Application name. The main service of the app owns the service account <app_name>-run."
  type        = string
}

variable "config_secret_id" {
  description = "Secret Manager secret ID of the app config, from the config_secret_id output of the cloud-run-app module. Mounted at /secrets/config.json. Null mounts no secret."
  type        = string
  default     = null
}

variable "config_secret_version" {
  description = "Version of the app config secret, from the config_secret_version output of the cloud-run-app module. A change restarts the instance on the new config."
  type        = string
  default     = null
}

# The shared CPU runs at 6.25% of the limit and bursts to the full limit. A
# limit below 1 vCPU allows at most 512Mi of memory.
variable "cpu" {
  description = "CPU limit of the container, from 0.08 to 8, for example 0.5 or 1"
  type        = string
  default     = "1"
}

variable "deletion_protection" {
  description = "Whether Terraform refuses to destroy the instance"
  type        = bool
  default     = true
}

variable "env_vars" {
  description = "Non-sensitive environment variables for the container. The module also sets BUCKET_NAME and MODE."
  type        = map(string)
  default     = {}
}

variable "gcp_project_id" {
  description = "GCP project ID"
  type        = string
}

variable "gcp_region" {
  description = "GCP region of the instance. Cloud Run instances do not run in europe-west1, us-central1 or us-east1."
  type        = string
}

variable "image" {
  description = "The image of a new instance. CI owns the image after the create (ADR 0005), so a change takes effect only with a new replace_key."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "memory" {
  description = "Memory limit of the container, for example 256Mi or 512Mi"
  type        = string
  default     = "512Mi"
}

variable "replace_key" {
  description = "Change it to delete the instance and create it again, such as when no update of it works. The replace needs deletion_protection = false."
  type        = string
  default     = ""
}

variable "role_name" {
  description = "What the instance does, for example gateway. The instance name is <app_name>-<role_name>, and MODE=<role_name> selects the role in the image of the app."
  type        = string
}
