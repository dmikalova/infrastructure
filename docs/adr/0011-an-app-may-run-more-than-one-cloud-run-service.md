# 11. An app may run more than one Cloud Run service

This decision records how an app runs a second Cloud Run service, and how CI
finds the services to deploy.

## Context

An app had one Cloud Run service with the name of the app. CI deployed the
new image to that one service by its name.

Some work does not fit in the main service. The deck list images of
keyforge-decks use all of the one CPU of its service. A burst of image
requests makes the pages slow. A second service with its own CPU stops this.
A larger CPU or more instances costs more than the free tier.

## Decision

**An app can have more than one service. Tofu is the only source of truth
for the services.**

- Every service of an app has the label `app=<app>`. The `cloud-run-app`
  module sets it from `app_name`.
- The main service has the name of the app. An extra service has the name
  `<app>-<role>`, for example `keyforge-decks-render`.
- The stack of the app calls the module once for each service. The extra
  service sets `service_name` and `create_shared = false`. It then uses the
  service account and the bucket of the main service. The main service holds
  the secret and the public bucket of the app.
- All the services run the same image. An environment variable, for example
  `MODE=render`, selects what an extra service does.
- CI updates the image of each service with the label `app=<app>`. It
  updates the main service last. CI fails if no service has the label.

**A private service uses IAM, not the network.**

- A private service sets `public = false` and `warm = false`. The warming
  service sends no ID token, so it cannot call a private service.
- `invokers` gives `roles/run.invoker` to the service accounts that call the
  service. The caller sends a Google ID token with the URL of the service as
  the audience.
- The ingress stays `INGRESS_TRAFFIC_ALL`. There is no VPC connector, no NAT
  and no load balancer, because they cost money.

## Consequences

The deploy service account needs no new role. `roles/run.developer` lets it
list and update the services. It already acts as the service account of the
main service, and an extra service uses the same one.

The module names the shared service account and bucket from `app_name`. An
extra service does not wait for the main service. For a new app, apply the
stack again if the extra service fails because the service account does not
exist yet.

A new service starts with the placeholder image (ADR 0005). It serves the
real image only after the next deploy of the app. Do not send traffic to a
new service before that deploy.
