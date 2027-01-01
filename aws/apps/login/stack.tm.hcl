stack {
  name        = "AWS login"
  description = "SES for the login email: the domains mail.keyforge.cards and mail.mklv.tech, their DNS records, and the send-only role of the login service"
  id          = "aws-apps-login"
  tags        = ["aws", "google", "sops"]

  after = [
    "/aws/infra/baseline",
    "/gcp/apps/login",
    "/gcp/infra/domains",
  ]
}
