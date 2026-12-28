# platform

Shared infrastructure for personal projects: one Hetzner x86 server (CPX02, Helsinki), reachable only through a Cloudflare Tunnel. Projects deploy onto it from their own repos' CI.

```
Internet ──► Cloudflare (DNS, TLS, Access) ──► tunnel "platform" ──► cloudflared (host service)
                                                                      ├─► localhost:<port>  app containers
                                                                      └─► localhost:22      SSH (Access-gated)

Hetzner server: Ubuntu 24.04, Docker, firewall with zero inbound rules.
```

## Layout

| File | What it manages |
|---|---|
| `terraform/server.tf` | Server, deny-all firewall, SSH keys |
| `terraform/tunnel.tf` | Tunnel, ingress rules, DNS records |
| `terraform/access.tf` | Cloudflare Access for SSH: CI service token policy, optional admin emails |
| `terraform/cloud-init.yaml.tftpl` | First-boot setup: Docker, cloudflared, `deploy` user, SSH hardening |
| `terraform/terraform.tfvars` | Non-secret config, including the `apps` routing table |
| `op.env` | 1Password references for every secret Terraform needs |

The server is disposable: it holds no data, and every change to it goes through `cloud-init.yaml.tftpl` and a server replacement. Nobody configures it by hand.

## Onboarding a project

Add an entry to `apps` in `terraform/terraform.tfvars`:

```hcl
my-student-loan-api = {
  hostname = "api.mystudentloan.uk"
  port     = 8104
  zone_id  = "<mystudentloan.uk zone id>"  # omit for farhamahmad.com hostnames
}
```

The project's compose file must publish its port on `127.0.0.1` only, and its CI deploys over SSH through the tunnel.

## Changing infrastructure

All applies run in CI (`.github/workflows/terraform.yml`):

1. Open a PR. CI posts the plan as a PR comment.
2. Merge to main. The apply job waits for approval of the `production` environment.
3. Approve it in the Actions run. CI re-plans against the current state and applies.

CI resolves `op.env` with the 1Password service account `ci` (read-only on the `dev` vault). Its token is the repo secret `OP_SERVICE_ACCOUNT_TOKEN`, the only secret kept in GitHub.

Set up by hand, not by Terraform (Terraform needs them before it can run): the Cloudflare API token, the R2 bucket `terraform-state` and its access keys, the CI deploy SSH key, the CI Access service token `platform-ci-deploy` (Cloudflare Zero Trust → Access → Service credentials; Terraform looks it up by name), and the `ci` service account. The 1Password items are `hetzner-api`, `cloudflare-api` (with `account_id`, `zone_id`), `cloudflare-r2-api`, `hetzner-ci-ssh` (an SSH Key item) and `cloudflare-access-ci` (`client_id`, `client_secret`); see `op.env` for field names.

Check it worked: the Cloudflare dashboard shows the `platform` tunnel as Healthy within a few minutes, and `https://api.farhamahmad.com` returns 404 from the tunnel instead of 530.

## Break-glass access

- **Through the tunnel:** set `admin_emails` (and `admin_ssh_key_name` for a Hetzner project key), apply, then `ssh -o ProxyCommand="cloudflared access ssh --hostname %h" admin@ssh.farhamahmad.com`.
- **Tunnel down:** use the Hetzner Cloud console (browser terminal), or `terraform apply -replace=hcloud_server.platform` to rebuild.

## Notes

- The tunnel token is stored in Terraform state (R2) and in the server's Hetzner metadata. Anyone holding it could connect a server to this tunnel, but couldn't use it to get into this one.
- `deploy` is in the `docker` group, which is effectively root on the box. It can only be reached with the CI key, through Cloudflare Access.
