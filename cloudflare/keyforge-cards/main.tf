# keyforge.cards on Cloudflare
#
# The zone mirrors the Cloud DNS zone, record for record. Cloudflare answers
# for the domain only after the nameservers at the registrar change, so
# applying this stack changes nothing for visitors. See ADR 0015 for the
# cutover steps.
#
# Only decks.keyforge.cards goes through the Cloudflare proxy for now. A
# crawler with thousands of IPs sends one search per IP to it, and every
# request woke a Cloud Run instance. The other names stay DNS-only until the
# proxy has proved itself on decks.

locals {
  domain = "keyforge.cards"

  # Names that Cloud Run domain mappings serve, as in Cloud DNS.
  cloud_run_names = [
    "admin", "amasser", "bingo", "bots", "chains", "codex", "data", "decks",
    "gallery", "keyfordle", "learn", "login", "www",
  ]
  proxied_names = ["decks"]

  # Apex records for the Cloud Run domain mapping of the apex.
  cloud_run_ipv4 = ["216.239.32.21", "216.239.34.21", "216.239.36.21", "216.239.38.21"]
  cloud_run_ipv6 = ["2001:4860:4802:32::15", "2001:4860:4802:34::15", "2001:4860:4802:36::15", "2001:4860:4802:38::15"]

  # Amazon SES: inbound mail (login) and the DKIM keys of the sending domains.
  ses_dkim = {
    "thdaw7rp55syojzxztrsrel7g2kfh5np._domainkey"      = "thdaw7rp55syojzxztrsrel7g2kfh5np.dkim.amazonses.com"
    "vsqulmlldujrjrowiqh6l6bmk24xn5gb._domainkey"      = "vsqulmlldujrjrowiqh6l6bmk24xn5gb.dkim.amazonses.com"
    "zhfxwgjriaen5bx7aegri2xgefao3lpd._domainkey"      = "zhfxwgjriaen5bx7aegri2xgefao3lpd.dkim.amazonses.com"
    "6unmukrgukwnzuhytb65l2k5xaw3m744._domainkey.mail" = "6unmukrgukwnzuhytb65l2k5xaw3m744.dkim.amazonses.com"
    "brfdhqcntowblrx7cbmvsyz34xberpzf._domainkey.mail" = "brfdhqcntowblrx7cbmvsyz34xberpzf.dkim.amazonses.com"
    "pdv57ldryvzkymmonjppzx5rmhnwbkcn._domainkey.mail" = "pdv57ldryvzkymmonjppzx5rmhnwbkcn.dkim.amazonses.com"
  }

  google_verification = [
    "google-site-verification=_gySrLQk2aXij1PLOUaUzQpyk9uimX3hYkr9PXaRP_4",
    "google-site-verification=CIwCA0TfUUVyMLklCwGjJlZTPfmG9NPzkEvRvkhTnbU",
  ]

  records = merge(
    { for i, ip in local.cloud_run_ipv4 : "apex-a-${i}" => { content = ip, name = local.domain, type = "A" } },
    { for i, ip in local.cloud_run_ipv6 : "apex-aaaa-${i}" => { content = ip, name = local.domain, type = "AAAA" } },
    { for i, v in local.google_verification : "apex-txt-${i}" => { content = v, name = local.domain, type = "TXT" } },
    {
      apex-mx = {
        content  = "inbound-smtp.us-west-2.amazonaws.com"
        name     = local.domain
        priority = 10
        ttl      = 3600
        type     = "MX"
      }
      mail-bounce-mx = {
        content  = "feedback-smtp.us-west-2.amazonses.com"
        name     = "bounce.mail.${local.domain}"
        priority = 10
        ttl      = 3600
        type     = "MX"
      }
      mail-bounce-spf = {
        content = "v=spf1 include:amazonses.com -all"
        name    = "bounce.mail.${local.domain}"
        ttl     = 3600
        type    = "TXT"
      }
      mail-dmarc = {
        content = "v=DMARC1; p=quarantine; adkim=s; aspf=r; pct=100"
        name    = "_dmarc.mail.${local.domain}"
        ttl     = 3600
        type    = "TXT"
      }
    },
    { for k, v in local.ses_dkim : "dkim-${k}" => { content = v, name = "${k}.${local.domain}", ttl = 3600, type = "CNAME" } },
    {
      for n in local.cloud_run_names : "cname-${n}" => {
        content = "ghs.googlehosted.com"
        name    = "${n}.${local.domain}"
        proxied = contains(local.proxied_names, n)
        type    = "CNAME"
      }
    },
  )
}

module "zone" {
  source = "${local.modules_dir}/cloudflare/zone"

  account_id = local.cloudflare_account_id
  domain     = local.domain
  records    = local.records
}

# Bot rule for decks.keyforge.cards
#
# keyforge-decks answers a search page with a small page that sets the mk_js
# cookie and reloads, unless the request already has a cookie. The gate
# package of mklv-ui does the check, and `gateLevel` in internal/server/gate.go
# of keyforge-decks picks the pages. A crawler with thousands of IPs runs no
# scripts, so it stops at that page, but each 403 still woke Cloud Run.
#
# These rules run the same check at the edge. A request that the gate would
# stop gets a 302 to /_gate, with its own URL after the "#". The fragment
# never reaches a server, so every request asks the edge for the same
# /_gate, and a cache rule answers it. Cloud Run sees one request per
# Cloudflare location and day. The /_gate page of keyforge-decks sets the
# cookie and goes back to the URL in the fragment.
#
# A block with a custom response would be simpler, but the free plan does not
# have it. The origin keeps its check, for a request that skips Cloudflare.
# Link preview bots pass, so a shared search keeps its preview.

locals {
  # The PreviewAgents of the gate package of mklv-ui.
  preview_agents = [
    "discordbot", "slackbot", "twitterbot", "facebookexternalhit", "telegrambot",
    "whatsapp", "linkedinbot", "redditbot", "mastodon", "bluesky", "skypeuripreview",
  ]

  # http.request.uri.query holds the raw query, so "q=" also matches "sq=" and
  # a "?x=1&q=" with an empty value. Those get the page once, which is harmless.
  # The path test is `queryPage` of gate.go: the parts of a deck page are not pages.
  decks_gate_expression = join(" and ", [
    "http.host eq \"decks.${local.domain}\"",
    "http.request.method in {\"GET\" \"HEAD\"}",
    "(http.request.uri.path eq \"/\" or (starts_with(http.request.uri.path, \"/d/\") and not ends_with(http.request.uri.path, \"/status\") and not http.request.uri.path contains \"/card/\" and not http.request.uri.path contains \"/decklist.\"))",
    "(http.request.uri.query contains \"q=\" or http.request.uri.query contains \"sort=\")",
    "not http.cookie contains \"mk_js=\"",
    "not http.cookie contains \"kf_session=\"",
    "not (${join(" or ", [for a in local.preview_agents : "lower(http.user_agent) contains \"${a}\""])})",
  ])
}

resource "cloudflare_ruleset" "decks_gate_redirect" {
  kind    = "zone"
  name    = "decks gate redirect"
  phase   = "http_request_dynamic_redirect"
  zone_id = module.zone.zone_id

  rules = [{
    action = "redirect"
    action_parameters = {
      from_value = {
        preserve_query_string = false
        status_code           = 302
        target_url = {
          expression = "concat(\"https://decks.${local.domain}/_gate#\", http.request.uri)"
        }
      }
    }
    description = "A search page without the script cookie goes to the gate page (decks gate.go)"
    enabled     = true
    expression  = local.decks_gate_expression
  }]
}

resource "cloudflare_ruleset" "decks_gate_cache" {
  kind    = "zone"
  name    = "decks gate cache"
  phase   = "http_request_cache_settings"
  zone_id = module.zone.zone_id

  rules = [{
    action = "set_cache_settings"
    action_parameters = {
      cache = true
      edge_ttl = {
        mode = "respect_origin"
      }
    }
    description = "The gate page is the same for everybody, so the edge keeps it, as the origin allows (s-maxage of /_gate)"
    enabled     = true
    expression  = "http.host eq \"decks.${local.domain}\" and http.request.uri.path eq \"/_gate\""
  }]
}
