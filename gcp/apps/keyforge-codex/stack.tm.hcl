stack {
  name        = "keyforge-codex Cloud Run"
  description = "Cloud Run service and database for Codex, the KeyForge rules glossary and rulings manager (codex.keyforge.cards)"
  id          = "gcp-apps-keyforge-codex"
  tags        = ["google", "google-beta", "sops"]

  after = [
    "/gcp/apps/keyforge-cards",
    "/gcp/apps/keyforge-learn",
    "/gcp/apps/login",
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
