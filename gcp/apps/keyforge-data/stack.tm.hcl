stack {
  name        = "keyforge-data"
  description = "Database, secret, derived data bucket, and data.keyforge.cards for keyforge-data"
  id          = "gcp-apps-keyforge-data"
  tags        = ["google", "google-beta", "postgresql"]

  # den/secrets reads keyforge-data-db and grants the den crawler access to the
  # bucket, so den/secrets comes after this stack. The Cloud Run service needs
  # the domain zone, the platform, and the deploy identity.
  after = [
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
