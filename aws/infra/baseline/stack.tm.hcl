stack {
  name        = "AWS Baseline"
  description = "AWS account foundation: the admin user and the role tofu-ci that the AWS stacks assume"
  id          = "aws-infra-baseline"
  tags        = ["aws", "google", "sops"]

  after = ["/gcp/infra/baseline"]
}
