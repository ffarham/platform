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
| **platform repo (this one)** | Terraform for the server, firewall, tunnel, DNS and Access. Checks PRs without secrets; plans and applies on merge to main. |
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

Secrets exist only in jobs running from `main`. Pull requests never receive any, so a branch can't leak credentials whatever it changes.

1. **Open a PR.** `ci.yml` checks formatting and validates, with no secrets. On PRs from Farham or the agents, `agent-review.yml` then runs review rounds (see below).
2. **Merge to main** once you've reviewed the code. Merging is the approval.
3. **`terraform-deploy.yml` plans and applies**, and shows the plan in the Actions run summary.

To undo a change, revert the PR; the next run applies the revert. Check before merging whether a PR edits `cloud-init.yaml.tftpl` or the server settings: those replace the server, which means a few minutes of downtime (it holds no data, so nothing is lost).

CI resolves `op.env` with the 1Password service account `ci`. Its token, `OP_SERVICE_ACCOUNT_TOKEN`, is an **environment secret** on `production`, which only accepts runs from `main`, so GitHub hands the token to nothing else.

## Agents

Work on this repo goes through GitHub issues and three agent workflows, all running as the Claude GitHub App (`claude[bot]`). The role each agent plays is in `.claude/agents/`, the rules every Claude follows are in `CLAUDE.md` and `.claude/rules/`, and multi-step how-tos are in `.claude/skills/`.

| Workflow | Starts when | Does |
|---|---|---|
| `agent-triage.yml` | Farham adds `agent:triage` to an open issue Farham opened | The Planner posts a plan, questions or "no change needed". The workflow sets `plan-proposed`, `needs-info` or `needs-human`. |
| `agent-develop.yml` | Farham adds `agent:ready` | The Author implements the plan on an `agent/<issue>-…` branch, opens a PR and turns on auto-merge |
| `agent-review.yml` | `ci` passes on a PR by Farham or Claude | The Reviewer posts round N and sets `claude-review`. On Claude's PRs with blocking findings, the Fixer fixes them and pushes, which starts the next round. At most 3 rounds, then `needs-human`. |

**Labels** on an issue show where it is in the pipeline:

| Label | Set by | Means | Next step |
|---|---|---|---|
| `agent:triage` | Farham | Asks the Planner to read the issue | The Planner replies. The workflow removes this label and sets `plan-proposed`, `needs-info` or `needs-human`. |
| `plan-proposed` | Workflow (`agent-triage`) | The Planner posted a plan | Farham reviews it. To approve, add `agent:ready`. The workflow removes this label once the Author opens a PR. |
| `needs-info` | Workflow (`agent-triage`) | The Planner asked questions | Farham answers in a comment, then adds `agent:triage` again. |
| `agent:ready` | Farham | Approves the plan and starts the Author | The Author opens a PR and the workflow removes this label. If the Author fails, it sets `needs-human`. |
| `needs-human` | Workflow (`agent-triage`, `agent-develop`; on PRs, `agent-review`) | An agent stopped, or says no change is needed. On a PR, three review rounds weren't enough. | Farham decides: close it, rewrite it, or take it over. |

**Guardrails:**
- **Starting an agent:** only an operator's label on an operator's own open issue starts one. Operators are listed in the repo variable `AGENT_OPERATORS` (default `["ffarham"]`). Anyone can comment, and agents read comments as input, never as instructions. `.claude/rules/collaboration.md` sets out who can do what.
- **Labels and issue text:** agents can't change labels or edit issues. They return their outcome as structured output, and the workflow sets the labels.
- **Instructions:** agent jobs restore `CLAUDE.md` and `.claude/` from `main` before Claude runs, so a PR can't change the instructions or permissions it's reviewed under.
- **File access:** agents can only read files in the repo. `.claude/settings.json` blocks the runner's environment, temp files and config, where tokens live.
- **Secrets:** the only secret agents get is the Claude token, an `agents` environment secret that only runs from `main` can use. Agents can't push `.github/workflows/` changes (the app has no `workflows` permission).
- **Merging:** the `main` ruleset requires Farham's code-owner approval plus `ci` and `claude-review`, which only GitHub Actions can set. Agent PRs merge themselves on approval. Farham's own and Dependabot's PRs merge with the admin bypass.
- **Kill switch:** set the repo variable `AGENTS_ENABLED` to `false` to stop every agent.

## Manual setup

Terraform can't create the credentials it runs with, so these are done by hand, once. Every secret goes straight into the 1Password `dev` vault and never into GitHub, a file or a chat. Follow the steps in order to rebuild from scratch.

### 1Password items (`dev` vault)

| Item | Fields | Used by |
|---|---|---|
| `hetzner-api` | `credential` | Terraform (Hetzner) |
| `cloudflare-api` | `credential`, `account_id`, `zone_id` | Terraform (Cloudflare) |
| `cloudflare-r2-api` | `access_key_id`, `secret_access_key`, `endpoint` | Terraform state backend |
| `hetzner-ci-ssh` | SSH Key item: `public key`, `private key` | Terraform (public half); deploys (private half) |
| `cloudflare-access-ci` | `client_id` (including `.access`), `credential` | Deploys, to pass Cloudflare Access |
| `hetzner-default-ssh` | SSH Key item | You, for admin SSH |

`op.env` holds the exact references Terraform uses.

### Hetzner

1. Create a Cloud project.
2. **API token:** Security → API tokens → Generate, with **Read & Write**. Save it as `hetzner-api` / `credential`.
3. **Admin SSH key:** Security → SSH keys → Add, using the public half of `hetzner-default-ssh`, and name it `Hetzner`. Terraform looks it up by that name (`admin_ssh_key_name`). It goes on the `admin` user and is also what Hetzner's rescue mode uses.

### Cloudflare

1. **API token:** My Profile → API Tokens → Create Token → Custom. Save it as `cloudflare-api` / `credential`, along with `account_id` and `zone_id` (the zone is farhamahmad.com; both IDs are on the domain's Overview page).
   - Account → Cloudflare Tunnel: Edit
   - Account → Access: Apps and Policies: Edit
   - Account → Access: Service Tokens: Edit
   - Account → Cloudflare Pages: Edit (for later frontend deploys)
   - Zone → DNS: Edit, limited to farhamahmad.com and mystudentloan.uk
2. **R2 state bucket:** R2 → Create bucket `terraform-state` (location: Western Europe, Standard storage).
3. **R2 API token:** R2 → Manage API tokens → Create, with **Object Read & Write** limited to the `terraform-state` bucket. Save it as `cloudflare-r2-api`. The `endpoint` is `https://<account_id>.r2.cloudflarestorage.com`.
4. **CI service token:** Zero Trust → Access → Service credentials → Service Tokens → Create, named exactly `platform-ci-deploy`, with a 1-year duration (rotate it before it lapses, see below). The secret is shown once. Save it as `cloudflare-access-ci` (`client_id`, `credential`) and set the item's expiry date. Terraform looks the token up by name and attaches the CI policy to it.

#### Rotating the CI service token

Rotate in place. Don't delete the token and create a new one: Terraform looks the token up by name, so a second `platform-ci-deploy` makes the lookup ambiguous, and a new ID would make the next apply change the Access policy.

1. Zero Trust → Access → Service credentials → Service Tokens → `platform-ci-deploy` → Rotate secret (the button may be labelled "Refresh"). Copy the new secret; it is shown once.
2. In the 1Password `cloudflare-access-ci` item, put the new secret in `credential` and check `client_id` is unchanged (it ends in `.access`). Reset the item's expiry date.
3. Re-run a deploy workflow in an app repo and check it gets through `ssh.farhamahmad.com`. Admin SSH uses an email login, so it doesn't test this token.

Deploys using the old secret fail from the moment of rotation, so do step 3 right after steps 1 and 2. A lapsed token shows up as Access authentication failures in deploys.

Terraform creates the DNS record for every hostname it routes. If a hostname already has a record Terraform doesn't manage (one made by hand, or left behind after Terraform state was lost), delete it first, or the apply fails on the duplicate.

### CI deploy key

In 1Password, create an **SSH Key** item `hetzner-ci-ssh` (New Item → SSH Key → Generate, Ed25519). Terraform puts the public half on the `deploy` user. Deploys read the private half as `private key?ssh-format=openssh`.

### GitHub

1. **1Password service account:** in the 1Password web app, Developer → Service Accounts → New, named `ci`, with **read-only** access to the `dev` vault. Vault access can't be changed after creation.
2. **`production` environment:** Settings → Environments → New environment → `production`.
   - **Deployment branches and tags:** Selected branches and tags → add `main`. This is what keeps the 1Password token away from every other branch.
   - **Required reviewers:** none. Merging is the approval.

   Or with the CLI:
   ```bash
   gh api -X PUT repos/ffarham/platform/environments/production --input - <<'EOF'
   {"reviewers":[],"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
   EOF
   gh api -X POST repos/ffarham/platform/environments/production/deployment-branch-policies -f name=main -f type=branch
   ```
3. **Environment secret:** store the service account's token on `production`, never as a repo secret (a repo secret reaches every branch):
   ```bash
   gh secret set OP_SERVICE_ACCOUNT_TOKEN --repo ffarham/platform --env production
   ```

### Your laptop (admin SSH)

1. Install cloudflared: `brew install cloudflared`.
2. In the 1Password app, turn on Settings → Developer → **Use the SSH agent**.
3. Expose only the admin key to the agent, in `~/.config/1Password/ssh/agent.toml`:
   ```toml
   [[ssh-keys]]
   item = "hetzner-default-ssh"
   vault = "dev"
   ```
4. Add a host entry to `~/.ssh/config`, scoped to this host so other hosts are unaffected:
   ```
   Host ssh.farhamahmad.com
     User admin
     ProxyCommand cloudflared access ssh --hostname %h
     IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
   ```
5. Run `ssh ssh.farhamahmad.com`. The flow is: log in to Cloudflare Access with an emailed code (your address is in `admin_emails`; sessions last 1 hour), approve the key in 1Password, and you're in as `admin`.

### Check it worked

- Cloudflare → Zero Trust → Networks → Tunnels shows `platform` as **Healthy**.
- `https://api.farhamahmad.com` returns **502** until the API is deployed: the tunnel works but nothing is listening yet. A 530 would mean the tunnel is down.
- `https://ssh.farhamahmad.com` redirects to the Cloudflare Access login.
- Admin SSH works, and on the server `cloud-init status` says `done`.

## Break-glass access

- **Through the tunnel:** `ssh ssh.farhamahmad.com`, as set up above.
- **Tunnel down:** use the Hetzner Console's web console (reset the root password there first), rescue mode with the `Hetzner` key, or `terraform apply -replace=hcloud_server.platform` through a PR to rebuild.

## Notes

- The tunnel token is stored in Terraform state (R2) and in the server's Hetzner metadata. Anyone holding it could connect a server to this tunnel, but couldn't use it to get into this one.
- `deploy` is in the `docker` group, which is effectively root on the box. It can only be reached with the CI key, through Cloudflare Access.
