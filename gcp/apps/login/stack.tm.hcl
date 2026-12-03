stack {
  name        = "login Cloud Run"
  description = "Cloud Run service of the keyforge.cards accounts (login.keyforge.cards and admin.keyforge.cards)"
  id          = "gcp-apps-login"
  tags        = ["google", "google-beta", "postgresql", "sops"]

  after = [
    "/aws/ses",
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/supabase/mklv",
  ]
}
