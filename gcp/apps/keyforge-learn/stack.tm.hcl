stack {
  name        = "keyforge-learn Cloud Run"
  description = "Cloud Run service and database for the KeyForge learn-to-play guide and rulings (learn.keyforge.cards)"
  id          = "gcp-apps-keyforge-learn"
  tags        = ["google", "google-beta", "sops"]

  after = [
    "/gcp/apps/keyforge-cards",
    "/gcp/apps/login",
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
