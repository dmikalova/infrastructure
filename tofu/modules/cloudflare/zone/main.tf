# Cloudflare Zone
#
# A free-plan zone with the settings every domain here shares: TLS mode Full,
# DNSSEC, and Bot Fight Mode off. Bot Fight Mode shows a challenge page, and
# no site here wants a visitor to see one.
#
# SSL mode Full encrypts the hop to the origin but does not check the
# certificate. Cloud Run domain mappings renew their certificates by looking
# at the DNS record, which a proxied record hides, so Strict would break at
# the first renewal.

terraform {
  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
    }
  }
}

resource "cloudflare_zone" "main" {
  account = {
    id = var.account_id
  }
  name = var.domain
  type = "full"
}

resource "cloudflare_zone_setting" "ssl" {
  setting_id = "ssl"
  value      = "full"
  zone_id    = cloudflare_zone.main.id
}

resource "cloudflare_bot_management" "main" {
  fight_mode = false
  zone_id    = cloudflare_zone.main.id
}

resource "cloudflare_zone_dnssec" "main" {
  status  = "active"
  zone_id = cloudflare_zone.main.id
}

resource "cloudflare_dns_record" "main" {
  for_each = var.records

  content  = each.value.content
  name     = each.value.name
  priority = each.value.priority
  proxied  = each.value.proxied
  ttl      = each.value.proxied ? 1 : each.value.ttl
  type     = each.value.type
  zone_id  = cloudflare_zone.main.id
}
