# 12. AWS trusts GCP service accounts

This decision records how this repository reaches the one AWS account, what
the account holds, and why no AWS key is in CI or in a service.

## Context

The login service (login.keyforge.cards) signs people in with an email link.
GCP has no email sending service. Amazon SES gives DKIM, bounce handling and
a low price for low volume, so the account now holds SES. It also holds a
backups bucket and the admin user, which were made by hand.

CI already reaches GCP without a key (ADR 0008). An AWS access key in SOPS
or in a service would be a long-lived credential that can leak. AWS IAM
trusts `accounts.google.com` as a web identity provider with no setup: a
role can trust the Google ID token of one service account.

| Option                         | Keys                 | Same path in CI and locally |
| ------------------------------ | -------------------- | --------------------------- |
| IAM user keys in SOPS          | One per reader       | Yes                         |
| GitHub OIDC provider in AWS    | None                 | No: a person needs a key    |
| Google ID token of a GCP SA    | None after bootstrap | Yes: both impersonate SAs   |

## Decision

**Every AWS stack assumes the role `tofu-ci` with a Google ID token of the
GCP service account `tofu-ci`. A service assumes its own role with the ID
token of its own service account.**

- **The token.** The google provider impersonates `tofu-ci`, as in the GCP
  stacks. The generated `_tofu.tf` reads `google_service_account_id_token`
  for `tofu-ci` with the audience `sts.amazonaws.com`. `tofu-ci` holds
  `roles/iam.serviceAccountOpenIdTokenCreator` on itself for this.
- **The trust.** AWS reads the `azp` claim as `accounts.google.com:aud`, and
  the `aud` claim as `accounts.google.com:oaud`. A role pins `sub` and `aud`
  to the numeric unique ID of the service account (ADR 0009), and `oaud` to
  `sts.amazonaws.com`.
- **The account ID is in `secrets/aws.sops.json`.** Every aws provider sets
  `allowed_account_ids` to it, so a wrong key cannot change another account.
- **The bootstrap used a static key once.** The role `tofu-ci` cannot make
  itself. For its first apply, `aws/infra/baseline` set
  `global.aws_static_key` and used a key of the admin user from
  `secrets/aws.sops.json`. After that apply, the global and the static
  provider went. No stack reads the key now. It stays in SOPS for the AWS
  CLI of a person. To bootstrap again, use `git log` on
  `aws/terramate.tm.hcl`.
- **Stacks.**
  - `aws/infra/baseline`: the imported admin user `dmikalova`, and the role
    `tofu-ci` with `AdministratorAccess`.
  - `aws/infra/backups`: the imported backups bucket. Its name holds a
    personal name, so it is in `secrets/dmikalova.sops.json`.
  - `aws/apps/login`: the SES identity `mail.keyforge.cards`, its DNS records
    in Cloud DNS, the configuration set, the SNS topic of the bounce events,
    and the role `service/login-ses`. The role may only call
    `ses:SendEmail` and `ses:SendRawEmail` from `login@mail.keyforge.cards`.
- **The login service has no AWS key.** It reads an ID token from the Cloud
  Run metadata server and calls STS `AssumeRoleWithWebIdentity`. The
  `gcp/apps/login` stack builds the role ARN from the account ID, because
  the role trusts the service account that this stack makes.
- **DMARC starts at `p=quarantine`.** SES is the only sender of the
  subdomain, and each message has an aligned DKIM signature and an aligned
  MAIL FROM. Add a `rua` when a report inbox exists.

## Consequences

- No stack and no service uses an AWS key after the bootstrap. The admin
  key in SOPS is only for the AWS CLI of a person, and the admin can
  rotate it at any time. The trust chain is GitHub → GCP (ADR 0008) → AWS.
- An AWS stack needs the GCP baseline: without the token grant, the plan
  fails before the aws provider starts.
- A person runs AWS plans with gcloud ADC only, as for GCP.
- A new SES account is in the sandbox. A person asks for production access
  in the console; no provider can do it.
- Email sign-in works only on Cloud Run, where the metadata server is.
