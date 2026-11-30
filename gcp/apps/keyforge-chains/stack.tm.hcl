stack {
  name        = "keyforge-chains Cloud Run"
  description = "Cloud Run service and database for keyforge-chains (chains.keyforge.cards)"
  id          = "gcp-apps-keyforge-chains"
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
