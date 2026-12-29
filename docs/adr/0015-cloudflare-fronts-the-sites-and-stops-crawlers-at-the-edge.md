# 15. Cloudflare fronts the sites and stops crawlers at the edge

This decision records why the domains move to Cloudflare, what the free plan
does here, and how a domain cuts over.

## Context

A crawler began to search decks.keyforge.cards in December 2026: 2.7M
requests a day. A sample of 8,600 requests came from 8,556 IPs, nearly all with
one request, and each had a browser user agent. keyforge-decks already
answered with a 403
(its `gate.go`), but each 403 woke Cloud Run, and one instance ran all day.
A limit per IP cannot stop a crawler that uses each IP once.

## Decision

**A domain is a Cloudflare free-plan zone, and the registrar delegates to
it.** Cloud DNS stops answering for a domain after its cutover.

- **TLS mode is Full, not Strict.** A Cloud Run domain mapping renews its
  certificate by reading the DNS record, which a proxied record hides.
  Full does not check the origin certificate.
- **A name is proxied only when it needs the edge.** decks is first.
  The others stay DNS-only until decks has proved the setup.
- **No challenge anywhere.** Bot Fight Mode, AI bot blocking, Browser
  Integrity Check and the security level are off, and no rule uses a
  managed challenge. Crawlers may read a site. Only a crawler that hits it
  over and over is stopped.
- **The edge runs the origin's gate.** A free redirect rule repeats `gated()`
  of keyforge-decks and sends the request to `/_gate`, with the request URL
  after a `#`. The fragment never reaches a server, so a cache rule keeps one
  copy of `/_gate` at each location and Cloud Run is not asked. The page sets
  the cookie and returns to the URL. The origin keeps its own check. A custom
  block response would be simpler, but it needs a paid plan.
- **Workers are not used.** The free plan allows 100k requests a day, which
  is under an hour of this crawler.

## Cutover of a domain

1. Apply the stack of the domain. The zone is pending, and nothing changes.
2. Compare the records with Cloud DNS.
3. Remove the DS record at the registrar, and wait for its TTL. The zone is
   signed by Google, and a DS for Google's key breaks it under Cloudflare.
4. Set the Cloudflare nameservers at the registrar.
5. When the zone is active, add the DS record that the stack outputs.

## Consequences

- Records live in two places until the modules write to Cloudflare. The
  Cloud Run app module still creates the Cloud DNS records.
- The gate page is copied from keyforge-decks. Change both together.
- The run.app URLs stay public, so a crawler can go around the edge.
