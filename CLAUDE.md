# platform

Shared infrastructure for Farham's personal projects: one Hetzner server (CPX02, Helsinki) reachable only through a Cloudflare Tunnel, managed with Terraform. Read `README.md` for the architecture and the manual setup steps.

## How changes ship

- Every change is a PR to `main`, and nothing merges without Farham's code-owner approval plus green `ci` and `claude-review`. Agent PRs have auto-merge turned on, so they merge as soon as Farham approves, and the merge deploys. Farham's own PRs are merged by hand with the admin bypass.
- `ci` checks every PR with no secrets: `terraform fmt -check -recursive` and `terraform validate` (after `terraform init -backend=false`).
- `agent-review` runs review rounds on PRs once `ci` passes.
- `terraform-deploy` plans and applies on merge to `main`. There is no other approval, so the PR is the only review: say in the PR description exactly what the apply will create, change or destroy.

## Rules

- **Never run `terraform plan` or `apply` with real credentials, and never use the 1Password CLI (`op`).** Locally, only `terraform fmt`, `terraform init -backend=false` and `terraform validate`.
- **Never read or print secrets.** `op.env` holds 1Password references, not values. Don't add secret values to any file, PR, issue or comment.
- **Changing `terraform/cloud-init.yaml.tftpl`, `server_type`, `location`, `image` or `ssh_keys` replaces the server.** The server holds no data, but every app on it goes down for a few minutes. Call this out at the top of the PR description.
- **Renaming or moving a resource** looks like destroy + create to Terraform. Use a `moved` block instead.
- **Keep secrets off branches.** Secrets reach only jobs on `main` through the `production` environment. In workflows:
  - never use `pull_request_target`
  - never pass secrets to jobs triggered by pull requests
  - never check out PR code in a job that has secrets
  - give each job the narrowest `permissions:` it needs
- **Agents can't change `.github/workflows/`**: the Claude GitHub App has no `workflows` permission, so GitHub rejects the push. If an issue needs a workflow change, the Planner says so and labels it `needs-human` instead of planning it.
- **Pin every GitHub Action to a full commit SHA** with the version in a comment, as the existing workflows do.
- **Mark anything secret-derived `sensitive`**, so it stays out of plan output; run summaries on this repo are public.
- **Keep the firewall with zero inbound rules.** All traffic arrives through the tunnel.

## Onboarding an app

1. Add an entry to `apps` in `terraform/terraform.tfvars`: `hostname`, `port`, and `zone_id` if the hostname isn't on farhamahmad.com.
2. Pick a port not already used by another app.
3. If the hostname already has a DNS record that Terraform doesn't manage, the apply fails on the duplicate. Say so in the PR so Farham can delete it first.
4. The app's own repo deploys over SSH through the tunnel as `deploy`, and publishes its port on `127.0.0.1` only.

## Style

- Comments explain why, not what, and stay short.
- Keep `README.md` in step with any change to setup, flow or architecture.
- Commit messages: imperative subject, a body explaining why when it isn't obvious.
