variable "account_id" {
  description = "Cloudflare account ID"
  type        = string
}

variable "domain" {
  description = "Domain name of the zone"
  type        = string
}

variable "records" {
  description = "DNS records by key. proxied sends the traffic through Cloudflare. priority is for MX. ttl 1 means automatic, and a proxied record must use it."
  type = map(object({
    content  = string
    name     = string
    priority = optional(number)
    proxied  = optional(bool, false)
    ttl      = optional(number, 300)
    type     = string
  }))
}
