# AWS baseline
#
# The account foundation. The admin user dmikalova was made by hand and is
# imported here. The role tofu-ci is what every AWS stack assumes: it trusts
# the Google ID tokens of the GCP service account tofu-ci (ADR 0011).

locals {
  admin_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
  admin_user_name  = "dmikalova"
}

# Admin user

import {
  id = local.admin_user_name
  to = aws_iam_user.admin
}

resource "aws_iam_user" "admin" {
  name = local.admin_user_name

  lifecycle {
    prevent_destroy = true
  }
}

# Attaching a policy that is already attached changes nothing.
resource "aws_iam_user_policy_attachment" "admin" {
  policy_arn = local.admin_policy_arn
  user       = aws_iam_user.admin.name
}

# The role tofu-ci

data "google_service_account" "tofu_ci" {
  account_id = local.service_account_id
}

# AWS reads the azp claim of a Google token as accounts.google.com:aud, and
# the aud claim as accounts.google.com:oaud. An ID token of a service account
# has the unique ID of that account in sub and azp, and the audience that the
# caller asked for in aud.
data "aws_iam_policy_document" "tofu_ci_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    condition {
      test     = "StringEquals"
      values   = [data.google_service_account.tofu_ci.unique_id]
      variable = "accounts.google.com:sub"
    }

    condition {
      test     = "StringEquals"
      values   = [data.google_service_account.tofu_ci.unique_id]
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

resource "aws_iam_role" "tofu_ci" {
  assume_role_policy   = data.aws_iam_policy_document.tofu_ci_trust.json
  description          = "OpenTofu, as the GCP service account tofu-ci"
  max_session_duration = 3600
  name                 = local.aws_role_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role_policy_attachment" "tofu_ci" {
  policy_arn = local.admin_policy_arn
  role       = aws_iam_role.tofu_ci.name
}
