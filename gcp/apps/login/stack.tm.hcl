stack {
  name        = "login Cloud Run"
  description = "Cloud Run service of the keyforge.cards and mklv.tech accounts (login.keyforge.cards, admin.keyforge.cards, login.mklv.tech and admin.mklv.tech)"
  id          = "gcp-apps-login"
  tags        = ["google", "google-beta", "postgresql", "sops"]

  after = [
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/supabase/mklv",
  ]
}
