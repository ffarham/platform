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
