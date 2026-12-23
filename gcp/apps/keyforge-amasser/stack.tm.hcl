stack {
  name        = "keyforge-amasser publish"
  description = "Service account and secret for the Amasser store publish workflow"
  id          = "gcp-apps-keyforge-amasser"
  tags        = ["google", "sops"]

  after = [
    "/gcp/infra/baseline",
    "/gcp/infra/platform",
    "/gcp/infra/workload-identity-federation",
  ]
}
