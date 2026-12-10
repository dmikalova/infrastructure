stack {
  name        = "AWS Backups"
  description = "The S3 bucket of the family backups, made by hand and imported"
  id          = "aws-infra-backups"
  tags        = ["aws", "google", "sops"]

  after = ["/aws/infra/baseline"]
}
