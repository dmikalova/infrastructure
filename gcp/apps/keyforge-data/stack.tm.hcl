stack {
  name        = "keyforge-data"
  description = "Database, secret, and derived data bucket for keyforge-data"
  id          = "gcp-apps-keyforge-data"
  tags        = ["google", "postgresql"]

  # den/secrets reads keyforge-data-db and grants the den crawler access to the
  # bucket, so den/secrets comes after this stack.
  after = [
    "/gcp/infra/baseline",
    "/supabase/mklv",
  ]
}
