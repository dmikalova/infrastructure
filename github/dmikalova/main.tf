# GitHub repositories for dmikalova
#
# This stack manages all repositories under the dmikalova GitHub account.
# State is stored in GCS bucket mklv-infrastructure-tfstate.

locals {
  gpg_secrets = provider::sops::file("${local.repo_root}/secrets/gpg.sops.json").data
}

module "repositories" {
  source = "${local.modules_dir}/github/repositories"

  owner = "dmikalova"
  # Every repository gets the conformance bot (mklv-conform) unless it sets
  # conform = false. Rolling out a few at a time: remove a repository's
  # conform = false once it is ready, unless a comment says it never will be.
  repositories = {
    brocket = {
      # Off until the larger rework it needs.
      conform     = false
      description = "run-or-raise script for declarative window navigation"
    }
    card-proxies = {
      description = "proxy print runs for missing and errata'd trading cards"
      topics      = ["mklv-deploy"]
    }
    den = {
      description = "home server config, autoinstall builder, and the den operational binary"
      topics      = ["mklv-deploy", "mklv-tailscale"]
    }
    diatom = {
      # Paseo threads replace it.
      archived    = true
      conform     = false
      description = "priority-queued agent loop harness"
    }
    discord-bots = {
      description = "Discord bots of keyforge.cards: card lookup and rulings review"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    dmikalova = {
      # Never conformed: the profile README, not a code project.
      conform     = false
      description = "personal profile"
      topics      = ["dmikalova-dev"]
    }
    dotfiles = {
      # Never conformed: configuration files, not a code project.
      conform     = false
      description = "personal dotfiles"
    }
    droid = {
      # Off: not a code project.
      conform = false
    }
    email-unsubscribe = {
      description = "Gmail inbox cleanup automation"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
    factorio-mods = {
      # Off: not on the standards.
      conform     = false
      description = "Collection of small Factorio mods"
      # Keeps its issues: it has open ones.
      has_issues = true
    }
    infrastructure = {
      description = "terramate infrastructure configuration"
      topics      = ["infra-deploy", "mklv-deploy"]
    }
    "keyforge.cards" = {
      description = "landing pages for keyforge.cards and its subdomains"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-amasser = {
      description = "Amasser browser extension: sync KeyForge decks from Master Vault to DoK and TCO"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-bingo = {
      description = "weekly KeyForge bingo board at bingo.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-chains = {
      description = "KeyForge Chains puzzle at chains.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-codex = {
      description = "Codex: KeyForge rules glossary and rulings manager at codex.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-data = {
      description = "shared KeyForge card data, Master Vault crawler, and query engine"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-decks = {
      description = "KeyForge deck gallery at decks.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-gallery = {
      description = "KeyForge card gallery at gallery.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-learn = {
      description = "KeyForge learn-to-play guide at learn.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-ui = {
      description = "KeyForge layer on mklv-ui: themes, texts and site registry for keyforge.cards sites"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    keyforge-wordle = {
      description = "daily KeyForge card-guessing game at keyfordle.keyforge.cards"
      topics      = ["keyforge-cards", "mklv-deploy"]
    }
    kestrel = {
      description = "dead-man's switch watcher: jobs ping it, it says so in Discord when they stop"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
    keyforge-scripts = {
      # Off: not on the standards.
      conform     = false
      description = "Collection of KeyForge scripts"
    }
    lists = {
      # Off until the larger rework it needs.
      conform     = false
      description = "manage lists"
    }
    login = {
      description = "centralized login portal for multi-domain authentication"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
    mklv-ui = {
      description = "shared UI framework for templ, Datastar and Tailwind sites, starting with themes"
      topics      = ["mklv-deploy"]
    }
    "mklv.tech" = {
      description = "warming service and landing page for mklv.tech"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
    paseo = {
      description = "Paseo image, threads plugin, agent profiles and shared skills for den"
      topics      = ["mklv-deploy"]
    }
    project-standards = {
      description = "standards every project follows, and the automation that keeps them in conformance"
      topics      = ["mklv-deploy"]
    }
    recipes = {
      # Off until the larger rework it needs.
      conform     = false
      description = "manage recipes"
    }
    rtorrent = {
      description = "rTorrent image for den, built from upstream rakshasa/rtorrent"
      topics      = ["mklv-deploy"]
    }
    synths = {
      # Never conformed: notes, not a code project.
      conform     = false
      description = "personal notes and resources on eurorack synths"
    }
    tasks = {
      description = "tracker of projects and work items for the user and the agents, at tasks.mklv.tech"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
    userscripts = {
      description = "Personal MV3 extension that loads user scripts from this repo, runs them on a schedule, and syncs their state to mklv.tech."
      topics      = ["mklv-tech"]
    }
    vex = {
      description = "a KeyForge-style card game engine in Go, playable in the browser"
      topics      = ["mklv-deploy", "mklv-tech"]
    }
  }
}

data "github_user" "current" {
  username = ""
}

resource "github_user_gpg_key" "main" {
  armored_public_key = base64decode(local.gpg_secrets.public_key_base64)
}

# keyforge-card-search became gallery.keyforge.cards on 2026-11-27, and
# keyforge-gallery on 2026-11-30. The moves rename the repository in place, so
# it keeps its history, and GitHub redirects the old names. The state has the
# gallery.keyforge.cards addresses.

moved {
  from = module.repositories.github_repository.repos["gallery.keyforge.cards"]
  to   = module.repositories.github_repository.repos["keyforge-gallery"]
}

moved {
  from = module.repositories.github_repository_dependabot_security_updates.repos["gallery.keyforge.cards"]
  to   = module.repositories.github_repository_dependabot_security_updates.repos["keyforge-gallery"]
}

moved {
  from = module.repositories.github_repository_ruleset.main["gallery.keyforge.cards"]
  to   = module.repositories.github_repository_ruleset.main["keyforge-gallery"]
}

# keyfordle became keyforge-wordle on 2026-12-03. The moves rename the
# repository in place, so it keeps its history, and GitHub redirects the old
# name. The site keeps keyfordle.keyforge.cards.

moved {
  from = module.repositories.github_repository.repos["keyfordle"]
  to   = module.repositories.github_repository.repos["keyforge-wordle"]
}

moved {
  from = module.repositories.github_repository_dependabot_security_updates.repos["keyfordle"]
  to   = module.repositories.github_repository_dependabot_security_updates.repos["keyforge-wordle"]
}

moved {
  from = module.repositories.github_repository_ruleset.main["keyfordle"]
  to   = module.repositories.github_repository_ruleset.main["keyforge-wordle"]
}
