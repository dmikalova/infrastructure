# The support inbox: email to support@keyforge.cards and support@mklv.tech.
#
# SES receives the email for both domains. A receipt rule saves the full
# email to a private bucket and publishes it to an SNS topic. SNS posts the
# message to the login service at admin.keyforge.cards/hooks/sns. The service
# checks the AWS signature and sends a short embed to Discord. No Lambda.
#
# The service accepts only the topics in its SNS_TOPIC_ARNS key, which
# gcp/apps/login builds from the topic names here.

locals {
  inbox_address = "support@${local.inbox_domain}"
  inbox_domain  = "keyforge.cards"
}

# Receiving domain

# SES receives only for a verified domain. Easy DKIM verifies it.
resource "aws_sesv2_email_identity" "inbox" {
  email_identity = local.inbox_domain

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }
}

resource "google_dns_record_set" "inbox_dkim" {
  count = 3

  managed_zone = local.dns_zone_name
  name         = "${aws_sesv2_email_identity.inbox.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${local.inbox_domain}."
  project      = local.project_id
  rrdatas      = ["${aws_sesv2_email_identity.inbox.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com."]
  ttl          = 3600
  type         = "CNAME"
}

resource "google_dns_record_set" "inbox_mx" {
  managed_zone = local.dns_zone_name
  name         = "${local.inbox_domain}."
  project      = local.project_id
  rrdatas      = ["10 inbound-smtp.${local.aws_region}.amazonaws.com."]
  ttl          = 3600
  type         = "MX"
}

# Email store

# The full email stays here. The Discord embed gives its key.
resource "aws_s3_bucket" "inbox" {
  bucket = "keyforge-cards-inbox-${data.aws_caller_identity.this.account_id}"
}

resource "aws_s3_bucket_public_access_block" "inbox" {
  block_public_acls       = true
  block_public_policy     = true
  bucket                  = aws_s3_bucket.inbox.id
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "inbox" {
  bucket = aws_s3_bucket.inbox.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "inbox" {
  bucket = aws_s3_bucket.inbox.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Support email is personal data. Keep it for one year only.
resource "aws_s3_bucket_lifecycle_configuration" "inbox" {
  bucket = aws_s3_bucket.inbox.id

  rule {
    id     = "expire"
    status = "Enabled"

    expiration {
      days = 365
    }

    filter {}
  }
}

data "aws_iam_policy_document" "inbox_bucket" {
  statement {
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.inbox.arn}/*"]

    condition {
      test     = "StringEquals"
      values   = [data.aws_caller_identity.this.account_id]
      variable = "AWS:SourceAccount"
    }

    condition {
      test     = "StringEquals"
      values   = [local.inbox_rule_arn]
      variable = "AWS:SourceArn"
    }

    principals {
      identifiers = ["ses.amazonaws.com"]
      type        = "Service"
    }
  }
}

resource "aws_s3_bucket_policy" "inbox" {
  bucket = aws_s3_bucket.inbox.id
  policy = data.aws_iam_policy_document.inbox_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.inbox]
}

# Topic

# SignatureVersion 2 signs with SHA-256. The service refuses version 1.
resource "aws_sns_topic" "inbox" {
  name              = "support-inbox"
  signature_version = 2
}

data "aws_iam_policy_document" "inbox_topic" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.inbox.arn]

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

resource "aws_sns_topic_policy" "inbox" {
  arn    = aws_sns_topic.inbox.arn
  policy = data.aws_iam_policy_document.inbox_topic.json
}

# Receipt rule

locals {
  inbox_rule_arn = "arn:aws:ses:${local.aws_region}:${data.aws_caller_identity.this.account_id}:receipt-rule-set/${aws_ses_receipt_rule_set.inbox.rule_set_name}:receipt-rule/support"
}

# One rule set can be active in a region. This is the only one.
resource "aws_ses_receipt_rule_set" "inbox" {
  rule_set_name = "keyforge-cards"
}

resource "aws_ses_active_receipt_rule_set" "inbox" {
  rule_set_name = aws_ses_receipt_rule_set.inbox.rule_set_name
}

# SES refuses email to other addresses of the domains: no rule matches them.
# The scan adds the spam, virus and DMARC verdicts that the service reads.
resource "aws_ses_receipt_rule" "support" {
  enabled       = true
  name          = "support"
  recipients    = [local.inbox_address, local.mklv_inbox_address]
  rule_set_name = aws_ses_receipt_rule_set.inbox.rule_set_name
  scan_enabled  = true
  tls_policy    = "Optional"

  s3_action {
    bucket_name       = aws_s3_bucket.inbox.id
    object_key_prefix = "support/"
    position          = 1
  }

  sns_action {
    encoding  = "UTF-8"
    position  = 2
    topic_arn = aws_sns_topic.inbox.arn
  }

  depends_on = [
    aws_s3_bucket_policy.inbox,
    aws_sns_topic_policy.inbox,
    aws_sesv2_email_identity.inbox,
    aws_sesv2_email_identity.mklv_inbox,
  ]
}

# Subscriptions

# SNS posts both topics to the hook: support email, and the bounce and
# complaint events of the login email. The hook confirms each subscription
# itself, and it accepts only the topics in its SNS_TOPIC_ARNS key.
resource "aws_sns_topic_subscription" "hook" {
  for_each = {
    events = aws_sns_topic.events.arn
    inbox  = aws_sns_topic.inbox.arn
  }

  confirmation_timeout_in_minutes = 5
  endpoint                        = "https://admin.keyforge.cards/hooks/sns"
  endpoint_auto_confirms          = true
  protocol                        = "https"
  topic_arn                       = each.value
}
