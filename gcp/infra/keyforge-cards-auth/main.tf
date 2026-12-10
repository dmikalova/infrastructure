# keyforge.cards auth project
#
# Google allows one consent screen per project. mklv-infrastructure keeps
# the mklv.tech brand for the Gmail client of email-unsubscribe, so the
# Google sign-in of login.keyforge.cards has its own project (ADR 0013).
#
# The project holds only the consent screen and the Web OAuth client. No
# API manages those, so a person makes them in the console, and the client
# ID and secret go to secrets/gcp.sops.json. The project has no billing
# account and no APIs.
#
# A service account cannot make a project with no organization. A person
# made this one with gcloud and gave tofu-ci roles/owner, and it is
# imported here.

locals {
  auth_project_id = "keyforge-cards-auth"
  owner_email     = provider::sops::file("${local.repo_root}/secrets/dmikalova.sops.json").data.email
}

import {
  id = local.auth_project_id
  to = google_project.auth
}

resource "google_project" "auth" {
  name       = local.auth_project_id
  project_id = local.auth_project_id

  lifecycle {
    prevent_destroy = true
  }
}

# The bindings that gcloud made. Adding a binding that exists changes
# nothing.
resource "google_project_iam_member" "owner" {
  for_each = toset([
    "serviceAccount:${local.service_account_id}",
    "user:${local.owner_email}",
  ])

  member  = each.value
  project = google_project.auth.project_id
  role    = "roles/owner"
}
