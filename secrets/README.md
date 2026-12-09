# Infrastructure Secrets

This folder holds the SOPS files that the stacks read (ADR 0002). A Cloud KMS
key wraps the data key of each file. `.sops.yaml` at the repository root names
the key.

## Usage

A stack reads a file with the SOPS provider in `locals`:

```hcl
locals {
  discord_secrets = provider::sops::file("${local.repo_root}/secrets/discord.sops.json").data
}
```

To change a value, edit the file with `sops`. It decrypts and encrypts with
your gcloud Application Default Credentials:

```bash
sops secrets/discord.sops.json
```

Then update the break-glass copy of the file in Bitwarden.
