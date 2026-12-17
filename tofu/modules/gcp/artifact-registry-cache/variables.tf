variable "cache_days" {
  description = "Delete a cached image this many days after it was cached, unless it is one of the keep_count newest of its package"
  type        = number
  default     = 14
}

variable "description" {
  description = "Description of the repository"
  type        = string
}

variable "gcp_region" {
  description = "GCP region of the repository"
  type        = string
}

variable "keep_count" {
  description = "Number of the newest images of each package that the cleanup always keeps"
  type        = number
  default     = 5
}

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "public_repository" {
  description = "A preset upstream, such as DOCKER_HUB. Set this or upstream_url"
  type        = string
  default     = null
}

variable "reader_members" {
  description = "IAM members that can pull from the repository"
  type        = list(string)
  default     = []
}

variable "repository_id" {
  description = "ID of the repository, the last part of its URL"
  type        = string
}

variable "upstream_url" {
  description = "URL of a custom upstream registry, such as https://ghcr.io. Set this or public_repository"
  type        = string
  default     = null

  validation {
    condition     = (var.upstream_url == null) != (var.public_repository == null)
    error_message = "Set exactly one of upstream_url and public_repository."
  }
}
