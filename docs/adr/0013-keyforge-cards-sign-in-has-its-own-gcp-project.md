# 13. keyforge.cards sign-in has its own GCP project

This decision records why the Google OAuth client of login.keyforge.cards
is not in `mklv-infrastructure`, and what IaC can and cannot do for it.

## Context

Google gives one consent screen (brand) per project. The brand shows its
name to each person who signs in with Google. `mklv-infrastructure` holds
the OAuth client of email-unsubscribe, which asks for the restricted Gmail
scopes. That client stays in Testing mode with the mklv.tech brand.

The keyforge.cards login asks only for `openid`, `email` and `profile`, so
it can go to production with no review. It needs the keyforge.cards brand.

No public API manages the external consent screen or a standard Web OAuth
client. The `google_iap_brand` and `google_iap_client` resources are for
IAP only, need an organization, and their API is deprecated.

| Option                                 | Brand shown          | Work                         |
| -------------------------------------- | -------------------- | ---------------------------- |
| One brand in `mklv-infrastructure`     | One for both apps    | None                         |
| Move every resource to a new project   | Per project          | Days, with downtime          |
| A project only for the OAuth client    | keyforge.cards       | One project, console steps   |

## Decision

**The project `keyforge-cards-auth` holds only the consent screen and the
Web OAuth client of login.keyforge.cards.**

- **The stack `gcp/infra/keyforge-cards-auth` imports the project** and its
  owner bindings. A service account cannot make a project with no
  organization, so a person made it once with gcloud and gave `tofu-ci`
  `roles/owner`.
- **No billing account and no APIs.** An OAuth client needs neither.
- **A person makes the consent screen and the client in the console.** The
  client ID and secret go to `KEYFORGE_CARDS_OAUTH_CLIENT_ID` and
  `KEYFORGE_CARDS_OAUTH_CLIENT_SECRET` in `secrets/gcp.sops.json`, and the
  login stack carries them to the service.
- **Everything else stays in `mklv-infrastructure`.** An OAuth client needs
  no IAM link to the project of the service that uses it.

## Consequences

- The brand of each app is right, and email-unsubscribe keeps its Gmail
  consent.
- The consent screen is not in code. The login repo `docs/setup.md` lists
  its settings.
- A second keyforge.cards OAuth client goes in this project.

## Amendment (2027-01-01): email-unsubscribe is gone

The service, the data and the OAuth client of email-unsubscribe are gone. The
decision stays: `mklv-infrastructure` keeps the mklv.tech brand, and
keyforge.cards keeps its own project.
