# 11. AWS holds only SES for the login email

This decision records why one AWS account is in this repository, what it
may hold, and how its credentials flow.

## Context

The login service (login.keyforge.cards) signs people in with an email link.
It needs a sender with good delivery, DKIM, bounce handling and a low price
for low volume. Everything else of the projects is in GCP. GCP has no email
sending service.

| Option        | Cost at low volume        | Infrastructure as code | Notes                             |
| ------------- | ------------------------- | ---------------------- | --------------------------------- |
| Amazon SES    | About $0.10 per 1000      | AWS provider           | Sandbox until AWS approves        |
| A mail SaaS   | Free tier, then a plan    | Few providers          | Another account and privacy terms |
| Own SMTP host | A host and its reputation | Ansible or by hand     | Poor delivery from a new IP       |

## Decision

**Amazon SES in us-west-2 sends the login email. AWS holds nothing else.**

- **One stack, `aws/ses`.** It makes the SES identity `mail.keyforge.cards`
  with Easy DKIM, the MAIL FROM domain `bounce.mail.keyforge.cards`, the
  configuration set `login`, account-level suppression of bounces and
  complaints, and an SNS topic for those events.
- **DNS stays in Cloud DNS.** The stack writes the DKIM CNAMEs, the MAIL
  FROM MX and SPF records, and the DMARC record into the `keyforge-cards`
  zone with the google provider.
- **DMARC starts at `p=quarantine`.** SES is the only sender of the
  subdomain, and each message has an aligned DKIM signature and an aligned
  MAIL FROM. A `p=none` phase only collects reports, and no report inbox
  exists on keyforge.cards. Add a `rua` when one exists.
- **The provider key is the only hand-made AWS credential.** A person makes
  the IAM user `tofu-infrastructure` and its key, and puts the key in
  `secrets/aws.sops.json`. Only the aws provider reads it.
- **The service key is minted here.** The IAM user `login-ses` may only call
  `ses:SendEmail` and `ses:SendRawEmail` on the identity and the
  configuration set, with the From address `login@mail.keyforge.cards`.
  Its key goes to the Secret Manager secret `login-ses`, and the login stack
  folds it into the config of the service.

## Consequences

- The aws provider fails at plan time without `secrets/aws.sops.json`. The
  first change waited on a branch until the file existed.
- The access key of `login-ses` is in the tofu state. That is the same as
  for the other keys that tofu mints (ADR 0002).
- A new SES account is in the sandbox. A person asks for production access
  in the console; no provider can do it.
- A second AWS use needs a new decision, not a new stack in `aws/`.
