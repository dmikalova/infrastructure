stack {
  name        = "SES for login"
  description = "The SES sending domain mail.keyforge.cards, its DNS records, and the send-only key of the login service"
  id          = "aws-ses"
  tags        = ["aws", "google", "sops"]

  after = [
    "/gcp/infra/baseline",
    "/gcp/infra/domains",
  ]
}
