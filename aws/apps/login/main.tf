# SES for the sign-in emails of login.keyforge.cards. The sender of
# login.mklv.tech is in mklv.tf.
#
# The login service sends one kind of email: a sign-in link that a person
# asked for. It sends from login@mail.keyforge.cards. A subdomain keeps the
# reputation of this mail apart from anything keyforge.cards may send later.
#
# DNS for keyforge.cards is in Cloud DNS (gcp/infra/domains), so this stack
# writes the DKIM, MAIL FROM and DMARC records there. The login service has
# no AWS key: it assumes the send-only role with the Google ID token of its
# service account (ADR 0012).

locals {
  dns_zone_name     = "keyforge-cards"
  from_address      = "login@${local.mail_domain}"
  mail_domain       = "mail.keyforge.cards"
  mail_from_domain  = "bounce.${local.mail_domain}"
  configuration_set = "login"
}

# Sending domain

resource "aws_sesv2_email_identity" "mail" {
  configuration_set_name = aws_sesv2_configuration_set.login.configuration_set_name
  email_identity         = local.mail_domain

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

# Easy DKIM always gives three tokens. The count is fixed, so the plan does
# not wait for the tokens.
resource "google_dns_record_set" "dkim" {
  count = 3

  managed_zone = local.dns_zone_name
  name         = "${aws_sesv2_email_identity.mail.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${local.mail_domain}."
  project      = local.project_id
  rrdatas      = ["${aws_sesv2_email_identity.mail.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com."]
  ttl          = 3600
  type         = "CNAME"
}

# The custom MAIL FROM domain makes SPF align with the From domain for
# DMARC. Without its MX, SES falls back to amazonses.com and SPF does not
# align; DKIM still does.
resource "aws_sesv2_email_identity_mail_from_attributes" "mail" {
  behavior_on_mx_failure = "USE_DEFAULT_VALUE"
  email_identity         = aws_sesv2_email_identity.mail.email_identity
  mail_from_domain       = local.mail_from_domain
}

resource "google_dns_record_set" "mail_from_mx" {
  managed_zone = local.dns_zone_name
  name         = "${local.mail_from_domain}."
  project      = local.project_id
  rrdatas      = ["10 feedback-smtp.${local.aws_region}.amazonses.com."]
  ttl          = 3600
  type         = "MX"
}

resource "google_dns_record_set" "mail_from_spf" {
  managed_zone = local.dns_zone_name
  name         = "${local.mail_from_domain}."
  project      = local.project_id
  rrdatas      = ["\"v=spf1 include:amazonses.com -all\""]
  ttl          = 3600
  type         = "TXT"
}

# DMARC starts at quarantine, not at none. SES is the only sender of this
# subdomain, and every message carries an aligned DKIM signature and an
# aligned MAIL FROM. A p=none phase would only collect reports, and no
# report inbox exists on keyforge.cards: a rua on another domain needs that
# domain to authorize it. Add a rua here once an inbox exists.
resource "google_dns_record_set" "dmarc" {
  managed_zone = local.dns_zone_name
  name         = "_dmarc.${local.mail_domain}."
  project      = local.project_id
  rrdatas      = ["\"v=DMARC1; p=quarantine; adkim=s; aspf=r; pct=100\""]
  ttl          = 3600
  type         = "TXT"
}

# Bounces and complaints

# Account-level suppression: SES drops mail to an address that bounced or
# complained, for every configuration set.
resource "aws_sesv2_account_suppression_attributes" "this" {
  suppressed_reasons = ["BOUNCE", "COMPLAINT"]
}

resource "aws_sesv2_configuration_set" "login" {
  configuration_set_name = local.configuration_set

  delivery_options {
    tls_policy = "REQUIRE"
  }

  reputation_options {
    reputation_metrics_enabled = true
  }

  sending_options {
    sending_enabled = true
  }

  suppression_options {
    suppressed_reasons = ["BOUNCE", "COMPLAINT"]
  }
}

# The events go to an SNS topic. SNS posts them to the hook of the login
# service, which sends them to Discord (inbox.tf).
resource "aws_sns_topic" "events" {
  name              = "ses-login-events"
  signature_version = 2
}

data "aws_iam_policy_document" "events" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.events.arn]

    condition {
      test     = "StringEquals"
      values   = [data.aws_caller_identity.this.account_id]
      variable = "AWS:SourceAccount"
    }

    principals {
      identifiers = ["ses.amazonaws.com"]
      type        = "Service"
    }
  }
}

resource "aws_sns_topic_policy" "events" {
  arn    = aws_sns_topic.events.arn
  policy = data.aws_iam_policy_document.events.json
}

resource "aws_sesv2_configuration_set_event_destination" "events" {
  configuration_set_name = aws_sesv2_configuration_set.login.configuration_set_name
  event_destination_name = "sns-events"

  event_destination {
    enabled              = true
    matching_event_types = ["BOUNCE", "COMPLAINT", "REJECT", "RENDERING_FAILURE", "DELIVERY_DELAY"]

    sns_destination {
      topic_arn = aws_sns_topic.events.arn
    }
  }

  depends_on = [aws_sns_topic_policy.events]
}

# The login service

data "aws_caller_identity" "this" {}

# The service account of the login service, made by the gcp/apps/login
# stack. That stack also builds the ARN of the role below from its name.
data "google_service_account" "login" {
  account_id = "login-run"
}

# The same claims as the role tofu-ci (aws/infra/baseline): sub and azp are
# the unique ID of the service account, aud is the audience it asked for.
data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    condition {
      test     = "StringEquals"
      values   = [data.google_service_account.login.unique_id]
      variable = "accounts.google.com:sub"
    }

    condition {
      test     = "StringEquals"
      values   = [data.google_service_account.login.unique_id]
      variable = "accounts.google.com:aud"
    }

    condition {
      test     = "StringEquals"
      values   = [local.aws_audience]
      variable = "accounts.google.com:oaud"
    }

    principals {
      identifiers = ["accounts.google.com"]
      type        = "Federated"
    }
  }
}

resource "aws_iam_role" "login" {
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  description          = "The login service, as its GCP service account: send the login email"
  max_session_duration = 3600
  name                 = "login-ses"
  path                 = "/service/"
}

# Least privilege: send only, only through the identities of the two domains
# and this configuration set, and only from their two login addresses.
data "aws_iam_policy_document" "send" {
  statement {
    actions = ["ses:SendEmail", "ses:SendRawEmail"]
    resources = [
      aws_sesv2_email_identity.mail.arn,
      aws_sesv2_email_identity.mklv.arn,
      aws_sesv2_configuration_set.login.arn,
    ]

    condition {
      test     = "StringEquals"
      values   = [local.from_address, local.mklv_from_address]
      variable = "ses:FromAddress"
    }
  }
}

resource "aws_iam_role_policy" "send" {
  name   = "ses-send-login"
  policy = data.aws_iam_policy_document.send.json
  role   = aws_iam_role.login.id
}
