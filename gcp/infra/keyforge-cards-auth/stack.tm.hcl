stack {
  name        = "keyforge.cards auth project"
  description = "The GCP project of the keyforge.cards Google sign-in: its consent screen and OAuth client"
  id          = "gcp-infra-keyforge-cards-auth"
  tags        = ["google", "sops"]

  after = ["/gcp/infra/baseline"]
}
