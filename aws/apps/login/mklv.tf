# The email of mklv.tech: the sender of the sign-in emails of
# login.mklv.tech, and the domain that receives support@mklv.tech.
#
# The second domain of the login service has its own sender, so its email
# names mklv.tech (login ADR 0008). It uses the configuration set, the events
# and the role of main.tf. The DNS zone of mklv.tech is in Cloud DNS too.

locals {
  mklv_dns_zone_name    = "mklv-tech"
  mklv_from_address     = "login@${local.mklv_mail_domain}"
  mklv_inbox_address    = "support@${local.mklv_inbox_domain}"
  mklv_inbox_domain     = "mklv.tech"
  mklv_mail_domain      = "mail.mklv.tech"
  mklv_mail_from_domain = "bounce.${local.mklv_mail_domain}"
}

resource "aws_sesv2_email_identity" "mklv" {
  configuration_set_name = aws_sesv2_configuration_set.login.configuration_set_name
  email_identity         = local.mklv_mail_domain

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

resource "google_dns_record_set" "mklv_dkim" {
  count = 3

  managed_zone = local.mklv_dns_zone_name
  name         = "${aws_sesv2_email_identity.mklv.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${local.mklv_mail_domain}."
  project      = local.project_id
  rrdatas      = ["${aws_sesv2_email_identity.mklv.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com."]
  ttl          = 3600
  type         = "CNAME"
}

resource "aws_sesv2_email_identity_mail_from_attributes" "mklv" {
  behavior_on_mx_failure = "USE_DEFAULT_VALUE"
  email_identity         = aws_sesv2_email_identity.mklv.email_identity
  mail_from_domain       = local.mklv_mail_from_domain
}

resource "google_dns_record_set" "mklv_mail_from_mx" {
  managed_zone = local.mklv_dns_zone_name
  name         = "${local.mklv_mail_from_domain}."
  project      = local.project_id
  rrdatas      = ["10 feedback-smtp.${local.aws_region}.amazonses.com."]
  ttl          = 3600
  type         = "MX"
}

resource "google_dns_record_set" "mklv_mail_from_spf" {
  managed_zone = local.mklv_dns_zone_name
  name         = "${local.mklv_mail_from_domain}."
  project      = local.project_id
  rrdatas      = ["\"v=spf1 include:amazonses.com -all\""]
  ttl          = 3600
  type         = "TXT"
}

# SES is the only sender of this subdomain, as on mail.keyforge.cards.
resource "google_dns_record_set" "mklv_dmarc" {
  managed_zone = local.mklv_dns_zone_name
  name         = "_dmarc.${local.mklv_mail_domain}."
  project      = local.project_id
  rrdatas      = ["\"v=DMARC1; p=quarantine; adkim=s; aspf=r; pct=100\""]
  ttl          = 3600
  type         = "TXT"
}

# Receiving domain
#
# The receipt rule in inbox.tf takes support@mklv.tech. SES receives only for
# a verified domain, and Easy DKIM verifies it.

resource "aws_sesv2_email_identity" "mklv_inbox" {
  email_identity = local.mklv_inbox_domain

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

resource "google_dns_record_set" "mklv_inbox_dkim" {
  count = 3

  managed_zone = local.mklv_dns_zone_name
  name         = "${aws_sesv2_email_identity.mklv_inbox.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${local.mklv_inbox_domain}."
  project      = local.project_id
  rrdatas      = ["${aws_sesv2_email_identity.mklv_inbox.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com."]
  ttl          = 3600
  type         = "CNAME"
}

resource "google_dns_record_set" "mklv_inbox_mx" {
  managed_zone = local.mklv_dns_zone_name
  name         = "${local.mklv_inbox_domain}."
  project      = local.project_id
  rrdatas      = ["10 inbound-smtp.${local.aws_region}.amazonaws.com."]
  ttl          = 3600
  type         = "MX"
}
