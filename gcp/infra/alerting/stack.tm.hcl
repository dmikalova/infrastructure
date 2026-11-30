stack {
  name        = "GCP Alerting"
  description = "Alert policies and the push of the alerts topic to kestrel"
  id          = "gcp-infra-alerting"
  tags        = ["google", "google-beta", "sops"]

  after = [
    "/gcp/infra/baseline",
  ]
}
