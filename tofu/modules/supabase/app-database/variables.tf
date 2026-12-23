# Variables for app-database module

variable "app_name" {
  description = "Name of the application"
  type        = string
}

variable "supabase_project_ref" {
  description = "Supabase project reference ID (for connection URL construction)"
  type        = string
}

variable "supabase_region" {
  description = "Supabase project region (for pooler hostname construction)"
  type        = string
}

variable "drop_cascade" {
  description = "Drop the tables of the schema when tofu destroys it. Set it only in the apply before a planned removal."
  type        = bool
  default     = false
}
