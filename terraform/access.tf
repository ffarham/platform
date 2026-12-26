# SSH through the tunnel is gated by Cloudflare Access. CI authenticates with a
# service token; admins (optional) log in through the browser.

resource "cloudflare_zero_trust_access_service_token" "ci_deploy" {
  account_id = var.cloudflare_account_id
  name       = "platform-ci-deploy"
  duration   = "8760h"
}

resource "cloudflare_zero_trust_access_policy" "ci_deploy" {
  account_id = var.cloudflare_account_id
  name       = "platform-ssh-ci"
  decision   = "non_identity"
  include = [{
    service_token = { token_id = cloudflare_zero_trust_access_service_token.ci_deploy.id }
  }]
}

resource "cloudflare_zero_trust_access_policy" "admins" {
  count = length(var.admin_emails) > 0 ? 1 : 0

  account_id = var.cloudflare_account_id
  name       = "platform-ssh-admins"
  decision   = "allow"
  include    = [for email in var.admin_emails : { email = { email = email } }]
}

resource "cloudflare_zero_trust_access_application" "ssh" {
  account_id       = var.cloudflare_account_id
  name             = "platform-ssh"
  type             = "self_hosted"
  domain           = local.ssh_hostname
  session_duration = "1h"

  policies = concat(
    [{ id = cloudflare_zero_trust_access_policy.ci_deploy.id, precedence = 1 }],
    [for p in cloudflare_zero_trust_access_policy.admins : { id = p.id, precedence = 2 }],
  )
}
