# 14. An always-on process runs as a Cloud Run instance

This decision records where a process runs if it must stay connected all the
time, such as a Discord Gateway bot.

## Context

A Cloud Run service stops the CPU between requests. A process that holds an
outbound connection, such as the Discord Gateway websocket, misses its
heartbeats and loses the connection. The warming service does not help,
because it keeps the instance alive but not running.

The options and their monthly cost in us-west1 for 1 vCPU and 512 MiB:

| Option | Cost per month | Problem |
| --- | --- | --- |
| Service with instance-based billing and one minimum instance | About $50 | Costs the most |
| Worker pool | About $31 | The minimum is 1 full vCPU |
| Cloud Run instance (Preview) | About $3.25 | Preview terms; one run stops after 7 days |
| Compute Engine e2-micro | About $3.65 for the IPv4 address | A VM to patch |
| den | $0 | A den outage stops the process |

The VM needs an external IPv4 address, because Discord has no IPv6 address.
Cloud NAT also needs an IPv4 address, so it does not make this cheaper.

## Decision

**An always-on process runs as a Cloud Run instance.**

- The `cloud-run-instance` module makes the instance. It needs google-beta
  8.8 or later.
- The instance is an extra workload of an app (ADR 0011). Its name is
  `<app>-<role>`. It has the label `app=<app>` and the environment variable
  `MODE=<role>`.
- It runs as the service account of the main service of the app and mounts
  the config secret of the main service.
- It has no public URL and internal ingress only.
- The restart policy is `ALWAYS`. Cloud Run stops a run after 7 days, and the
  policy starts it again. The process must reconnect and catch up after a
  restart.
- The container listens on port 8080 for the startup probe.
- Tofu creates the instance with the placeholder image. CI owns the image
  (ADR 0005).

## Consequences

Only the process that must stay connected runs as an instance. Request work,
such as the Discord interactions endpoint, stays in a Cloud Run service that
scales to zero.

Cloud Run instances do not run in europe-west1, us-central1 or us-east1.

CI must also update the image of each instance with the label `app=<app>`.
`roles/run.developer` includes `run.instances.update`, so the deploy service
account needs no new role.

The feature is in Preview. If Google changes or removes it, move the process
to a worker pool or to den. The image does not change.
