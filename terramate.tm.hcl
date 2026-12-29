# Root Terramate configuration
# Common globals - providers are configured per directory using these versions

terramate {
  config {
    # Allow git to have unsaved changes when running plan/apply
    disable_safeguards = ["git"]
    experiments        = ["scripts"]
  }
}

script "apply" {
  description = "Tofu deployment"
  lets {
    provisioner = "tofu"
  }
  job {
    name        = "apply"
    description = "Run tofu apply"
    commands = [
      ["terramate", "generate"],
      [let.provisioner, "init"],
      [let.provisioner, "apply"],
    ]
  }
}

script "cicd" {
  description = "Non-interactive tofu deployment for CI/CD"
  lets {
    provisioner = "tofu"
  }
  job {
    name        = "cicd"
    description = "Run tofu apply with auto-approve"
    commands = [
      [let.provisioner, "init"],
      [let.provisioner, "validate"],
      [let.provisioner, "apply", "-auto-approve"],
    ]
  }
}

script "init" {
  description = "Run init for each stack"
  lets {
    provisioner = "tofu"
  }
  job {
    name        = "init"
    description = "Run tofu init for each stack"
    commands = [
      [let.provisioner, "init"],
    ]
  }
}

script "lock" {
  description = "Update provider lock files for all platforms"
  lets {
    provisioner = "tofu"
  }
  job {
    name        = "lock"
    description = "Run tofu providers lock for darwin and linux"
    commands = [
      [let.provisioner, "init"],
    ]
  }
}

script "upgrade" {
  description = "Run init for each stack"
  lets {
    provisioner = "tofu"
  }
  job {
    name        = "upgrade"
    description = "Run tofu upgrade for each stack"
    commands = [
      [let.provisioner, "init", "-upgrade"],
    ]
  }
}

globals {
  # GCS state bucket shared by all stacks
  state_bucket = "mklv-infrastructure-tfstate"

  # AWS Configuration (ADR 0011)
  aws = {
    # The role that every AWS stack assumes with a Google ID token of
    # tofu-ci, and the audience of that token. The account ID is in
    # secrets/aws.sops.json.
    audience  = "sts.amazonaws.com"
    region    = "us-west-2"
    role_name = "tofu-ci"
  }

  # GCP Configuration
  gcp = {
    # Billing reports group spend by these labels. Every generated google
    # provider sets them, so all resources that support labels get them.
    default_labels = {
      app        = terramate.stack.path.basename
      managed-by = "tofu"
    }
    project_id         = "mklv-infrastructure"
    region             = "us-west1"
    service_account_id = "tofu-ci@mklv-infrastructure.iam.gserviceaccount.com"
  }

  # Module sources and versions
  module_versions = {
    fabric = {
      source  = "github.com/GoogleCloudPlatform/cloud-foundation-fabric//modules"
      version = "v60.0.0"
    }
  }

  # Provider versions (shared across all directories)
  provider_versions = {
    aws         = "~> 6.0"
    b2          = "~> 0.14"
    cloudflare  = "~> 5.0"
    github      = "~> 6.0"
    google      = "~> 8.0"
    google-beta = "~> 8.0"
    namecheap   = "~> 2.0"
    postgresql  = "~> 1.25"
    random      = "~> 3.0"
    sops        = "~> 0.3"
    supabase    = "~> 1.12"
    tailscale   = "~> 0.29"
  }
}
