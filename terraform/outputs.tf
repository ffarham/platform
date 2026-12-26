output "server_ipv4" {
  description = "For reference only; nothing is reachable on it from outside."
  value       = hcloud_server.platform.ipv4_address
}

output "tunnel_id" {
  value = cloudflare_zero_trust_tunnel_cloudflared.platform.id
}

output "ssh_hostname" {
  value = local.ssh_hostname
}

# Store these in 1Password (dev/cf-access-ci) after the first apply; CI uses
# them to SSH through the tunnel.
output "ci_access_client_id" {
  value = cloudflare_zero_trust_access_service_token.ci_deploy.client_id
}

output "ci_access_client_secret" {
  value     = cloudflare_zero_trust_access_service_token.ci_deploy.client_secret
  sensitive = true
}
