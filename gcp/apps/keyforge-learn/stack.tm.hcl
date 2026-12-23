stack {
  name        = "keyforge-learn Cloud Run"
  description = "Cloud Run service for the KeyForge learn-to-play guide (learn.keyforge.cards)"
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
  ]
}
