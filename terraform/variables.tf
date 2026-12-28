variable "cloudflare_account_id" {
  type = string
}

variable "cloudflare_zone_id" {
  description = "Zone ID of the platform domain (farhamahmad.com)."
  type        = string
}

variable "platform_domain" {
  description = "Domain that hosts platform hostnames such as ssh.<domain>."
  type        = string
  default     = "farhamahmad.com"
}

variable "server_type" {
  description = "Hetzner server type. CPX = AMD x86, so images must be built for linux/amd64."
  type        = string
  default     = "cpx02"
}

variable "location" {
  description = "Hetzner location. hel1 (Helsinki) is the cheapest EU location for CPX."
  type        = string
  default     = "hel1"
}

variable "deploy_ssh_public_key" {
  description = "Public half of the CI deploy key (private half lives in 1Password)."
  type        = string
}

variable "ci_access_service_token_name" {
  description = "Name of the Cloudflare Access service token CI uses for SSH (created by hand)."
  type        = string
  default     = "platform-ci-deploy"
}

variable "admin_ssh_key_name" {
  description = "Optional name of an SSH key already in the Hetzner project, for break-glass admin access."
  type        = string
  default     = null
}

variable "admin_emails" {
  description = "Emails allowed through Cloudflare Access to SSH via the tunnel (browser login)."
  type        = list(string)
  default     = []
}

# Public hostnames routed through the tunnel to services on the server. Each
# project adds an entry here when it is onboarded. zone_id defaults to the
# platform zone; set it for hostnames on other domains (e.g. mystudentloan.uk).
variable "apps" {
  type = map(object({
    hostname = string
    port     = number
    zone_id  = optional(string)
  }))
  default = {}
}
