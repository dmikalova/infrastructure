stack {
  name        = "discord-bots Cloud Run"
  description = "Cloud Run service, Gateway instance and database for the Discord bots (bots.keyforge.cards)"
  id          = "gcp-apps-discord-bots"
  tags        = ["google", "google-beta", "sops"]

  # The keyforge-codex stack makes the Codex bot secret.
  after = [
    "/gcp/apps/keyforge-codex",
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
