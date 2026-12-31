stack {
  name        = "Cloudflare keyforge.cards"
  description = "The keyforge.cards zone on Cloudflare: DNS, TLS mode and bot rules"
  id          = "cloudflare-keyforge-cards"

  # manual: CI skips the stack until the Cloudflare setup is done. The API
  # token cannot make zones yet, and the failed apply stops the other stacks.
  tags = ["cloudflare", "manual", "sops"]
}
