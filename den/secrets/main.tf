# den reads exactly one secret, and this stack decides what is in it.
#
# Everything den needs at runtime is bundled into a single JSON blob so that
# the host service account carries a single binding. The list of keys below is
# the whole of what a compromised den can reach.

locals {
  airvpn_secrets  = provider::sops::file("${local.repo_root}/secrets/airvpn.sops.json").data
  den_secrets     = provider::sops::file("${local.repo_root}/secrets/den.sops.json").data
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
  # Paseo owns these. den only carries them to the containers.
  paseo_secrets    = provider::sops::file("${local.repo_root}/secrets/paseo.sops.json").data
  soulseek_secrets = provider::sops::file("${local.repo_root}/secrets/soulseek.sops.json").data
  ssh_secrets      = provider::sops::file("${local.repo_root}/secrets/ssh.sops.json").data

  paseo_data_buckets = toset(["mklv-keyforge-cards", "mklv-keyforge-data"])
}

# Created by the Backblaze stack, which owns the bucket and the key that
# reaches it. Folded in here because den reads one secret and this is it.
module "backup" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    den = "den-backup"
  }
}

# Created by the kestrel stack, which declares the check and mints its token.
# den is told the URL, never the token, and the URL is the whole credential.
module "healthcheck" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    kestrel = "kestrel-checks"
  }
}

# Created by the keyforge-data stack, which owns the keyforge_data schema and
# its role. The deck crawler on den writes the deck delta and reads the
# refresh queue.
module "keyforge_data_db" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    keyforge_data = "keyforge-data-db"
  }
}

# Created by the tasks stack, which mints the token. Agents on den read and
# change the tracker with it. It does not reach the personal projects.
module "tasks_agent" {
  source = "${local.modules_dir}/gcp/secret-manager-secret-data"

  project_id = local.project_id
  secrets = {
    tasks = "tasks-agent"
  }
}

# Samba keeps its own password database, so the login account's password does
# not reach it. Chosen rather than generated: a Mac asks for it at the Finder
# connect prompt, and a passphrase someone can read off a phone beats one that
# needs a gcloud login to recover.
module "host_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "den-host"
  data = merge({
    # The offsite repository: where kopia writes, the bucket-scoped key that
    # lets it, and the password that makes the ciphertext readable. The
    # endpoint and region are here because kopia reaches the bucket over
    # Backblaze's S3-compatible API; the B2 native API is closed to this key.
    B2_BUCKET   = module.backup.json.den.B2_BUCKET
    B2_ENDPOINT = module.backup.json.den.B2_ENDPOINT
    B2_KEY      = module.backup.json.den.B2_KEY
    B2_KEY_ID   = module.backup.json.den.B2_KEY_ID
    B2_REGION   = module.backup.json.den.B2_REGION
    # den's alerts are maintenance alerts, so they share the maintenance
    # webhook rather than splitting into a channel nobody watches.
    DISCORD_WEBHOOK_URL = local.discord_secrets.MAINTENANCE_WEBHOOK_URL
    # The user that a warning or an error mentions, because the channel is muted.
    DISCORD_USER_ID = local.discord_secrets.USER_ID
    # Chosen rather than generated, and kept in SOPS beside the LUKS
    # passphrase. It is the only secret in the backup path that cannot be
    # reissued: lose it and the bucket is noise. The SOPS files need the
    # Cloud KMS key, so with GCP gone only the Bitwarden break-glass copy of
    # den.sops.json recovers it (ADR 0002).
    KOPIA_PASSWORD = local.den_secrets.KOPIA_PASSWORD
    # Changing it silently breaks every connected client, including a Time
    # Machine target that then stops backing up and says nothing useful.
    SAMBA_PASSWORD = local.den_secrets.SAMBA_PASSWORD
    # The web logins of the apps on den.
    BESZEL_USERNAME   = local.den_secrets.BESZEL_USERNAME
    BESZEL_PASSWORD   = local.den_secrets.BESZEL_PASSWORD
    FLOOD_USERNAME    = local.den_secrets.FLOOD_USERNAME
    FLOOD_PASSWORD    = local.den_secrets.FLOOD_PASSWORD
    JELLYFIN_USERNAME = local.den_secrets.JELLYFIN_USERNAME
    JELLYFIN_PASSWORD = local.den_secrets.JELLYFIN_PASSWORD
    SLSKD_USERNAME    = local.den_secrets.SLSKD_USERNAME
    SLSKD_PASSWORD    = local.den_secrets.SLSKD_PASSWORD
    # The two Paseo instances. DM is the personal instance (paseo) and GS is
    # the work instance (paseo-work). den-user-env.service writes each set
    # into an env file for its quadlet. See den/docs/paseo.md.
    # - PASSWORD: the web UI password.
    # - CLAUDE_CODE_OAUTH_TOKEN: from `claude setup-token`.
    # - GH_TOKEN: a fine-grained PAT, scoped to the repos of that instance.
    # - NOTION_TOKEN: a Notion internal integration token, for the Notion MCP
    #   server. An empty value turns the server off for that instance.
    # - ANTHROPIC_API_KEY: a Console API key that spends the monthly API credit.
    #   Personal instance only. An empty value turns the credit provider off.
    PASEO_PASSWORD                     = local.paseo_secrets.DM_PASSWORD
    PASEO_CLAUDE_CODE_OAUTH_TOKEN      = local.paseo_secrets.DM_CLAUDE_CODE_OAUTH_TOKEN
    PASEO_GH_TOKEN                     = local.paseo_secrets.DM_GH_TOKEN
    PASEO_NOTION_TOKEN                 = local.paseo_secrets.DM_NOTION_TOKEN
    PASEO_ANTHROPIC_API_KEY            = local.paseo_secrets.DM_ANTHROPIC_API_KEY
    PASEO_WORK_PASSWORD                = local.paseo_secrets.GS_PASSWORD
    PASEO_WORK_CLAUDE_CODE_OAUTH_TOKEN = local.paseo_secrets.GS_CLAUDE_CODE_OAUTH_TOKEN
    PASEO_WORK_GH_TOKEN                = local.paseo_secrets.GS_GH_TOKEN
    PASEO_WORK_NOTION_TOKEN            = local.paseo_secrets.GS_NOTION_TOKEN
    # The tracker token of the agents, for the personal instance only.
    PASEO_TASKS_TOKEN = module.tasks_agent.json.tasks.TASKS_AGENT_TOKEN
    # The read-only Google key of the agents, as one line of JSON, for the
    # personal instance only.
    PASEO_GCP_KEY = jsonencode(jsondecode(base64decode(google_service_account_key.paseo_reader.private_key)))
    # The vpn pod. The forwarded ports of AirVPN are the only ones that gluetun
    # lets in, one for each app. See den/docs/vpn.md.
    AIRVPN_WIREGUARD_PRIVATE_KEY   = local.airvpn_secrets.WIREGUARD_PRIVATE_KEY
    AIRVPN_WIREGUARD_PRESHARED_KEY = local.airvpn_secrets.WIREGUARD_PRESHARED_KEY
    AIRVPN_WIREGUARD_ADDRESSES     = local.airvpn_secrets.WIREGUARD_ADDRESSES
    AIRVPN_TORRENT_PORT            = local.airvpn_secrets.TORRENT_PORT
    AIRVPN_SOULSEEK_PORT           = local.airvpn_secrets.SOULSEEK_PORT
    AIRVPN_FORWARDED_PORTS         = "${local.airvpn_secrets.TORRENT_PORT},${local.airvpn_secrets.SOULSEEK_PORT}"
    SOULSEEK_USERNAME              = local.soulseek_secrets.USERNAME
    SOULSEEK_PASSWORD              = local.soulseek_secrets.PASSWORD
    # The id_dmikalova SSH key, base64 and passphrase-encrypted, and its
    # passphrase. It signs git commits as dmikalova. It is a den secret and
    # not an app secret, so that each app that signs as dmikalova gets it
    # through the den-user-env allowlist.
    DMIKALOVA_SSH_KEY            = local.ssh_secrets.private_key_base64
    DMIKALOVA_SSH_KEY_PASSPHRASE = local.ssh_secrets.passphrase
    # The service account key of the keyforge-data deck crawler, as one line
    # of JSON. den-user-env writes it into the env file of the quadlet. See
    # den/docs/keyforge-data.md.
    KEYFORGE_DATA_GCP_KEY = jsonencode(jsondecode(base64decode(google_service_account_key.keyforge_data.private_key)))
    # The session pooler URL of the keyforge_data schema, for the same
    # crawler. The crawler makes its tables at start, and DDL needs the
    # session pooler. den-user-env writes it into the env file of the quadlet.
    KEYFORGE_DATA_DATABASE_URL = module.keyforge_data_db.json.keyforge_data.DATABASE_URL_SESSION
    },
    # One dead-man's switch per nightly job, named after the job that pings it.
    # Merged rather than listed, so declaring a check in the kestrel stack is
    # the only edit a new switch needs. den writes each value to a file under
    # /etc/den/healthcheck and `den ping <check>` reads it.
    {
      for name, url in module.healthcheck.json.kestrel :
      "HEALTHCHECK_URL_${name}" => url
    }
  )
}

# These build the machine, and no binding is written for them: the project
# owner already reads every secret, so the absence of a grant is what keeps
# den out. den must not read these. Root on den holding the passphrase to
# den's own disk defeats the encryption, and den reading GCP_KEY here would
# let it re-fetch a key that had just been revoked.
module "install_secret" {
  source = "${local.modules_dir}/gcp/secret-manager-project-secret"

  project_id = local.project_id
  secret_id  = "den-install"
  data = {
    GCP_KEY         = base64decode(google_service_account_key.den_host.private_key)
    LUKS_PASSPHRASE = local.den_secrets.LUKS_PASSPHRASE
    PASSWORD        = local.den_secrets.PASSWORD
    # Every install gets the same host key, so a reinstall never changes what
    # known_hosts trusts and the first connection is verified by construction.
    SSH_HOST_ED25519_KEY = local.den_secrets.SSH_HOST_ED25519_KEY
  }
}

# The host identity.
resource "google_service_account" "den_host" {
  account_id   = "den-host"
  description  = "den reads its own runtime secret and nothing else"
  display_name = "den Host"
  project      = local.project_id
}

# Scoped to this one account on purpose. roles/iam.serviceAccountKeyAdmin at
# the project level would let anything running as tofu-ci mint a key for
# tofu-ci itself, which is a permanent copy of project admin. Here the worst
# it can mint is another den-host key, and den-host reads one secret.
resource "google_service_account_iam_member" "tofu_mints_den_host_key" {
  member             = "serviceAccount:${local.service_account_id}"
  role               = "roles/iam.serviceAccountKeyAdmin"
  service_account_id = google_service_account.den_host.name
}

# Minted here rather than on den so the key has a declared owner. A key den
# issued itself would outlive a rebuild with nothing tracking it, and revoking
# it would mean first discovering that it existed. Rotate with -replace.
resource "google_service_account_key" "den_host" {
  service_account_id = google_service_account.den_host.name

  depends_on = [google_service_account_iam_member.tofu_mints_den_host_key]
}

resource "google_secret_manager_secret_iam_member" "den_host_reads_host_secret" {
  member    = "serviceAccount:${google_service_account.den_host.email}"
  project   = local.project_id
  role      = "roles/secretmanager.secretAccessor"
  secret_id = module.host_secret.secret_id
}

# The keyforge-data deck crawler on den copies its raw store to the private
# keyforge-cards bucket, and its index build writes to the private
# keyforge-data bucket. It has its own identity, not den-host: the container
# must not read the den-host secret, which holds every secret of den.
resource "google_service_account" "keyforge_data" {
  account_id   = "keyforge-data-den"
  description  = "The keyforge-data deck crawler on den writes its raw store to the keyforge-cards bucket"
  display_name = "keyforge-data on den"
  project      = local.project_id
}

# Scoped to this one account, for the reason on tofu_mints_den_host_key.
resource "google_service_account_iam_member" "tofu_mints_keyforge_data_key" {
  member             = "serviceAccount:${local.service_account_id}"
  role               = "roles/iam.serviceAccountKeyAdmin"
  service_account_id = google_service_account.keyforge_data.name
}

# Rotate with -replace. den gets the new key at its next secrets fetch.
resource "google_service_account_key" "keyforge_data" {
  service_account_id = google_service_account.keyforge_data.name

  depends_on = [google_service_account_iam_member.tofu_mints_keyforge_data_key]
}

# The bucket belongs to the keyforge-cards stack. objectAdmin, because the
# push replaces the open shard and the manifests, and deletes a closed open
# shard.
resource "google_storage_bucket_iam_member" "keyforge_data_writes_raw" {
  bucket = "mklv-keyforge-cards"
  member = "serviceAccount:${google_service_account.keyforge_data.email}"
  role   = "roles/storage.objectAdmin"
}

# The bucket belongs to the keyforge-data stack. `kfdata build-index` writes
# the deck index there every hour. objectAdmin, because the build replaces
# manifest.json and deletes the old snapshots.
resource "google_storage_bucket_iam_member" "keyforge_data_writes_derived" {
  bucket = "mklv-keyforge-data"
  member = "serviceAccount:${google_service_account.keyforge_data.email}"
  role   = "roles/storage.objectAdmin"
}

# The bucket belongs to the keyforge-cards stack. `kfdata publish-locales`
# writes the language files, data/locales.json and the card images of each
# language there every hour. `kfdata build-index` writes the copies of the
# accolade images to images/accolades/ (keyforge-data ADR 0014). objectUser,
# because the run replaces data/locales.json. The condition keeps the
# account out of the other paths of the public bucket.
resource "google_storage_bucket_iam_member" "keyforge_data_writes_locales" {
  bucket = "mklv-keyforge-cards-public"
  member = "serviceAccount:${google_service_account.keyforge_data.email}"
  role   = "roles/storage.objectUser"

  condition {
    title      = "locales-paths"
    expression = "resource.name.startsWith(\"projects/_/buckets/mklv-keyforge-cards-public/objects/data/cards/\") || resource.name == \"projects/_/buckets/mklv-keyforge-cards-public/objects/data/locales.json\" || resource.name.startsWith(\"projects/_/buckets/mklv-keyforge-cards-public/objects/images/cards/\") || resource.name.startsWith(\"projects/_/buckets/mklv-keyforge-cards-public/objects/images/accolades/\")"
  }
}

# The service belongs to the keyforge-decks stack. `kfdata build-index` sets
# the annotation mklv.tech/index-version on its template after a new index,
# so Cloud Run rolls a new revision that boots on it. The old revision serves
# until the new one is ready. The update needs actAs on the runtime account.
resource "google_cloud_run_v2_service_iam_member" "keyforge_data_rolls_decks" {
  location = local.gcp_region
  member   = "serviceAccount:${google_service_account.keyforge_data.email}"
  name     = "keyforge-decks"
  project  = local.project_id
  role     = "roles/run.developer"
}

resource "google_service_account_iam_member" "keyforge_data_acts_as_decks" {
  member             = "serviceAccount:${google_service_account.keyforge_data.email}"
  role               = "roles/iam.serviceAccountUser"
  service_account_id = "projects/${local.project_id}/serviceAccounts/keyforge-decks-run@${local.project_id}.iam.gserviceaccount.com"
}

# The agents of the personal Paseo instance read logs, metrics, services, DNS
# records, costs and the KeyForge data. Do not grant roles/viewer: a bucket can
# give its data to project viewers, and the tofu state holds secrets.
resource "google_service_account" "paseo_reader" {
  account_id   = "paseo-reader"
  description  = "The Paseo agents on den read logs, metrics, services, DNS, costs and KeyForge data"
  display_name = "Paseo reader on den"
  project      = local.project_id
}

resource "google_project_iam_member" "paseo_reader" {
  for_each = toset([
    "roles/bigquery.jobUser",
    "roles/dns.reader",
    "roles/logging.viewer",
    "roles/monitoring.viewer",
    "roles/run.viewer",
  ])

  member  = "serviceAccount:${google_service_account.paseo_reader.email}"
  project = local.project_id
  role    = each.key
}

# The dataset belongs to the baseline stack.
resource "google_bigquery_dataset_iam_member" "paseo_reader_reads_billing" {
  dataset_id = "billing_export"
  member     = "serviceAccount:${google_service_account.paseo_reader.email}"
  project    = local.project_id
  role       = "roles/bigquery.dataViewer"
}

# The KeyForge buckets are the shared data of den, the services and the agents.
# The keyforge-cards and keyforge-data stacks own them.
resource "google_storage_bucket_iam_member" "paseo_reader_reads_data" {
  for_each = local.paseo_data_buckets

  bucket = each.key
  member = "serviceAccount:${google_service_account.paseo_reader.email}"
  role   = "roles/storage.objectViewer"
}

# The agents write data only while the owner permits it. This account has no
# key, and no resource here lets paseo-reader act as it. The owner opens it for
# a limited time with `paseo-write` (dotfiles), which adds a binding that
# expires. Do not add that binding here: it would make the access permanent.
# See ADR 0008.
resource "google_service_account" "paseo_writer" {
  account_id   = "paseo-writer"
  description  = "The Paseo agents on den write KeyForge data as this account while the owner permits it"
  display_name = "Paseo writer on den"
  project      = local.project_id
}

# A list request names the bucket and not an object, so the condition below
# would refuse it.
resource "google_storage_bucket_iam_member" "paseo_writer_reads_data" {
  for_each = local.paseo_data_buckets

  bucket = each.key
  member = "serviceAccount:${google_service_account.paseo_writer.email}"
  role   = "roles/storage.objectViewer"
}

# The condition keeps the scans, the originals and the publish state out of
# reach. Soft delete keeps an object of this bucket for 7 days after a delete.
resource "google_storage_bucket_iam_member" "paseo_writer_writes_raw" {
  bucket = "mklv-keyforge-cards"
  member = "serviceAccount:${google_service_account.paseo_writer.email}"
  role   = "roles/storage.objectUser"

  condition {
    title      = "raw-paths"
    expression = "resource.name.startsWith(\"projects/_/buckets/mklv-keyforge-cards/objects/raw/\")"
  }
}

# This bucket has no soft delete, because a build can make its data again.
resource "google_storage_bucket_iam_member" "paseo_writer_writes_derived" {
  bucket = "mklv-keyforge-data"
  member = "serviceAccount:${google_service_account.paseo_writer.email}"
  role   = "roles/storage.objectUser"
}

# Scoped to this one account, for the reason on tofu_mints_den_host_key.
resource "google_service_account_iam_member" "tofu_mints_paseo_reader_key" {
  member             = "serviceAccount:${local.service_account_id}"
  role               = "roles/iam.serviceAccountKeyAdmin"
  service_account_id = google_service_account.paseo_reader.name
}

# Rotate with -replace. den gets the new key at its next secrets fetch.
resource "google_service_account_key" "paseo_reader" {
  service_account_id = google_service_account.paseo_reader.name

  depends_on = [google_service_account_iam_member.tofu_mints_paseo_reader_key]
}
