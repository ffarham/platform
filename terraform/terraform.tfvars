# Non-secret configuration. Secrets (API tokens, R2 keys) come from the
# environment; see README.md.

# cloudflare_account_id and cloudflare_zone_id are not secret but are passed as
# TF_VAR_* alongside the tokens so they stay in one place (1Password).

apps = {
  personal-website-api = {
    hostname = "api.farhamahmad.com"
    port     = 8103
  }
}

# Break-glass admin access (key already in the Hetzner project).
admin_ssh_key_name = "Hetzner"

# Emails allowed through Cloudflare Access to SSH in as admin (browser login
# with a one-time code), alongside CI's service token.
admin_emails = ["farham329@gmail.com"]
