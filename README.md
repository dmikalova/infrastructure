# Infrastructure

This repo contains [Terramate](https://terramate.io/) stacks with
[OpenTofu](https://opentofu.org/) for managing personal infrastructure. Secrets
are encrypted with [SOPS](https://github.com/getsops/sops) and a Cloud KMS key.

## Structure

```txt
├── aws/                    # AWS stacks: SES for the login email, backups
├── gcp/                    # Google Cloud Platform stacks
├── github/                 # GitHub repository management
├── secrets/                # SOPS-encrypted secrets
└── tofu/
    └── modules/            # Reusable OpenTofu modules
```

## Setup

Do this once on a new machine. Install `gcloud`, `sops`, `tofu` and
`terramate` (the dotfiles install them), then log in:

```bash
gcloud auth login
gcloud auth application-default login
gcloud auth application-default set-quota-project mklv-infrastructure
sops -d secrets/github.sops.json | head
```

The Application Default Credentials do two things:

- OpenTofu reads the state in the GCS bucket `mklv-infrastructure-tfstate`.
- SOPS decrypts `secrets/*.sops.json` with the Cloud KMS key in `.sops.yaml`.
  Your account has the `cloudkms.cryptoKeyEncrypterDecrypter` role on that key
  (`gcp/infra/baseline`). There is no key file to copy.

If the credentials are missing or expired, `tofu plan` fails with:

```txt
Invalid value for "file" parameter: failed to decrypt file: Error getting data
key: 0 successful groups required, got 0.
```

Run `gcloud auth application-default login` again.

### Break-glass copy

If the GCP project or the KMS key is lost, the SOPS files cannot be decrypted.
Keep the plaintext of each file in Bitwarden. Update the copy when a value
changes.

## Usage

```bash
# Generate all Terramate files (from repo root)
terramate generate

# Plan all stacks
terramate run -- tofu init
terramate run -- tofu plan

# Apply all stacks
terramate run -- tofu apply

# Run only on changed stacks (git-aware)
terramate run --changed -- tofu plan

# Run in a specific stack
cd github/dmikalova
tofu init && tofu plan
```

## Features

- GitHub repositories with branch rulesets and signed commits
- GCP infrastructure with Workload Identity Federation
- Encrypted secrets with SOPS and a Cloud KMS key
- State stored in GCS bucket `mklv-infrastructure-tfstate`
