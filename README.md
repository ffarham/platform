# platform

Shared infrastructure for personal projects: one Hetzner x86 server (CPX02, Helsinki), reachable only through a Cloudflare Tunnel. Projects deploy onto it from their own repos' CI.

## Architecture

```mermaid
flowchart LR
  visitor(["Website visitor"])
  admin(["You (admin)"])

  subgraph op["1Password · dev vault"]
    secrets["API tokens: Hetzner, Cloudflare, R2<br/>hetzner-ci-ssh (CI deploy key)<br/>cloudflare-access-ci (service token)"]
  end

  subgraph gh["GitHub"]
    platformRepo["platform repo<br/>terraform workflow"]
    appRepo["app repos<br/>deploy workflows"]
  end

  subgraph cf["Cloudflare"]
    dns["DNS<br/>api.farhamahmad.com<br/>ssh.farhamahmad.com"]
    access["Access<br/>guards ssh.*<br/>CI: service token<br/>you: email code"]
    edge["Tunnel 'platform'<br/>ingress rules"]
    r2[("R2 bucket<br/>terraform-state")]
    pages["Pages<br/>frontends"]
  end

  subgraph hz["Hetzner · CPX02 · hel1"]
    fw["Firewall<br/>no inbound rules"]
    subgraph server["Server platform-1 · Ubuntu 24.04"]
      cloudflared["cloudflared<br/>(host service)"]
      sshd["sshd :22<br/>users: deploy, admin<br/>keys only, no root"]
      subgraph docker["Docker"]
        api["personal-website API<br/>127.0.0.1:8103"]
      end
    end
  end

  %% Website traffic
  visitor -- "HTTPS" --> pages
  visitor -- "HTTPS api.*" --> dns --> edge
  edge -- "http://localhost:8103" --> cloudflared --> api

  %% SSH (deploys and admin)
  appRepo -- "SSH as deploy<br/>+ service token" --> access
  admin -- "SSH as admin<br/>+ email login" --> access
  access --> edge
  edge -- "ssh://localhost:22" --> cloudflared --> sshd

  %% Outbound-only connection from the server
  cloudflared -. "outbound tunnel<br/>(no open ports)" .-> edge

  %% Infrastructure management
  platformRepo -- "plan / apply<br/>(after your approval)" --> hz
  platformRepo -- "tunnel, DNS, Access" --> cf
  platformRepo <-- "state" --> r2
  op -. "secrets at run time<br/>(ci service account)" .-> platformRepo
  op -. "deploy key + service token" .-> appRepo
```

What each part does:

| Component | Role |
|---|---|
| **1Password `dev` vault** | Single source of every secret. CI reads it at run time with the read-only `ci` service account. Nothing secret is stored in GitHub except that account's token. |
| **platform repo (this one)** | Terraform for the server, firewall, tunnel, DNS and Access. Plans on PRs, applies on merge after you approve the `production` environment. |
| **App repos** | Build their own images and deploy over SSH through the tunnel, as the `deploy` user. |
| **Cloudflare DNS** | Every hostname is a CNAME to the tunnel, proxied, so the server's IP is never published. |
| **Cloudflare Access** | Lock in front of `ssh.farhamahmad.com`: CI shows the service token, you log in with an emailed code. |
| **Cloudflare Tunnel** | Routes each hostname to a localhost port on the server, and anything else to 404. |
| **Cloudflare R2** | Terraform state (`terraform-state` bucket). Holds the tunnel token in plain text, so its keys are as sensitive as the Hetzner token. |
| **Cloudflare Pages** | Hosts the frontends. Not managed here. |
| **Hetzner firewall** | Zero inbound rules: nothing on the internet can connect to the server directly. |
| **cloudflared** | Runs on the host. Dials out to Cloudflare and carries all inbound traffic back over that connection. |
| **sshd** | Key-only. `deploy` (CI, in the docker group) and `admin` (you, sudo). Root login disabled. |
| **Docker** | Runs each app, publishing its port on `127.0.0.1` only, so it's reachable only through cloudflared. |

A request to `api.farhamahmad.com` goes visitor → Cloudflare DNS → tunnel → cloudflared → `localhost:8103`. A deploy goes CI → Access (service token) → tunnel → cloudflared → sshd (deploy key) → `docker compose up`.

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
