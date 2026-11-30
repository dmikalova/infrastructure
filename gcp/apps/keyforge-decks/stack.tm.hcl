stack {
  name        = "keyforge-decks Cloud Run"
  description = "Cloud Run service for keyforge-decks (decks.keyforge.cards)"
  id          = "gcp-apps-keyforge-decks"
  tags        = ["google", "google-beta", "sops"]

  # The keyforge-data stack makes the database secret and the deck index
  # bucket that this service reads.
  after = [
    "/gcp/apps/keyforge-data",
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
    "/github/dmikalova",
    "/supabase/mklv",
  ]
}
