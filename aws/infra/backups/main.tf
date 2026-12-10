# Backups
#
# An S3 bucket of family backups, made by hand and imported. Its name holds
# a personal name, so it is in secrets/dmikalova.sops.json. Only the bucket
# itself is managed. Its versioning, encryption and public access settings
# stay as they were made in the console.

locals {
  bucket_name = provider::sops::file("${local.repo_root}/secrets/dmikalova.sops.json").data.AWS_BACKUPS_BUCKET_NAME
}

import {
  id = local.bucket_name
  to = aws_s3_bucket.backups
}

resource "aws_s3_bucket" "backups" {
  bucket = local.bucket_name

  lifecycle {
    prevent_destroy = true
  }
}
