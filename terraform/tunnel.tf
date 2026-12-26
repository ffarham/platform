locals {
  ssh_hostname = "ssh.${var.platform_domain}"
}

resource "random_bytes" "tunnel_secret" {
  length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "platform" {
  account_id    = var.cloudflare_account_id
  name          = "platform"
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.tunnel_secret.base64
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "platform" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.platform.id
}

# cloudflared runs on the host, so services are reached on localhost. App
# containers publish their port on 127.0.0.1 only.
resource "cloudflare_zero_trust_tunnel_cloudflared_config" "platform" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.platform.id

  config = {
    ingress = concat(
      [for name, app in var.apps : {
        hostname = app.hostname
        service  = "http://localhost:${app.port}"
      }],
      [
        {
          hostname = local.ssh_hostname
          service  = "ssh://localhost:22"
        },
        {
          service = "http_status:404"
        },
      ],
    )
  }
}

resource "cloudflare_dns_record" "apps" {
  for_each = var.apps

  zone_id = coalesce(each.value.zone_id, var.cloudflare_zone_id)
  name    = each.value.hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.platform.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "Managed by Terraform (platform tunnel)"
}

resource "cloudflare_dns_record" "ssh" {
  zone_id = var.cloudflare_zone_id
  name    = local.ssh_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.platform.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "Managed by Terraform (platform tunnel)"
}
