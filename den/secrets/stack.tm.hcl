stack {
  name        = "den Secrets"
  description = "The one secret den reads at runtime, and the installer secrets it must not"
  id          = "den-secrets"
  tags        = ["den", "sops"]

  # The tailnet key, the backup credentials and the healthcheck URL are folded
  # into the runtime secret, so all three have to exist first. The
  # keyforge-cards stack makes the bucket that the keyforge-data crawler writes.
  # The keyforge-data stack makes the database secret and the derived data
  # bucket of the same crawler.
  after = [
    "/backblaze/den-backup",
    "/gcp/apps/keyforge-cards",
    "/gcp/apps/keyforge-data",
    "/gcp/apps/kestrel",
    "/gcp/apps/tasks",
    "/tailscale/tailnet",
  ]
}
