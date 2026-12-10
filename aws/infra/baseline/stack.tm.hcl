stack {
  name        = "AWS Baseline"
  description = "AWS account foundation: the admin user and the role tofu-ci that the AWS stacks assume"
  id          = "aws-infra-baseline"
  tags        = ["aws", "google", "sops"]

  after = ["/gcp/infra/baseline"]
}

# The role tofu-ci does not exist before this stack, so the first apply uses
# the static key. Remove this once the role exists (ADR 0011).
globals {
  aws_static_key = true
}
