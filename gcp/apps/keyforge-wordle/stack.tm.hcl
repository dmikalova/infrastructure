stack {
  name        = "keyforge-wordle Cloud Run"
  description = "Cloud Run service and database for keyfordle.keyforge.cards"
  id          = "gcp-apps-keyforge-wordle"
  tags        = ["google", "google-beta", "sops"]

  after = [
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
