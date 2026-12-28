resource "hcloud_ssh_key" "deploy" {
  name       = "platform-ci-deploy"
  public_key = var.deploy_ssh_public_key
}

data "hcloud_ssh_key" "admin" {
  count = var.admin_ssh_key_name == null ? 0 : 1
  name  = var.admin_ssh_key_name
}

# No rules = no inbound traffic at all. Everything arrives through the
# Cloudflare Tunnel, which cloudflared opens from the inside.
resource "hcloud_firewall" "platform" {
  name = "platform-deny-inbound"
}

resource "hcloud_server" "platform" {
  name         = "platform-1"
  server_type  = var.server_type
  image        = "ubuntu-24.04"
  location     = var.location
  firewall_ids = [hcloud_firewall.platform.id]

  # Hetzner puts these keys on root; cloud-init then disables root login and
  # moves access to the deploy and admin users.
  ssh_keys = concat(
    [hcloud_ssh_key.deploy.id],
    [for k in data.hcloud_ssh_key.admin : k.id],
  )

  # sensitive() keeps the tunnel token out of plan output, which CI posts
  # publicly on PRs.
  user_data = sensitive(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    tunnel_token      = data.cloudflare_zero_trust_tunnel_cloudflared_token.platform.token
    deploy_public_key = trimspace(var.deploy_ssh_public_key)
    admin_public_keys = [for k in data.hcloud_ssh_key.admin : trimspace(k.public_key)]
  }))

  # GHCR and other registries need IPv4 for outbound pulls.
  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  labels = {
    managed-by = "terraform"
    role       = "platform"
  }
}
