# platform

Shared infrastructure for Farham's personal projects: one Hetzner server (CPX02, Helsinki), reachable only through a Cloudflare Tunnel and managed with Terraform. `README.md` has the architecture and the manual setup steps.

## Layout

- `terraform/`: the server, firewall, tunnel, DNS and Access. `terraform.tfvars` holds non-secret config, including the `apps` routing table.
- `op.env`: 1Password references (never values) for the secrets Terraform needs.
- `.github/workflows/`: `ci` checks PRs; `terraform-deploy` applies on merge to main; `agent-*` run the agents.
- `.claude/`: rules (always or path-scoped), skills (how-tos) and the agent role prompts in `agents/`.

## How changes ship

- Every change is a PR to `main`. Nothing merges without Farham's code-owner approval plus green `ci` and `claude-review`.
- Agent PRs auto-merge once Farham approves. Farham's own PRs and Dependabot's are merged with the admin bypass.
- Merging deploys: `terraform-deploy` plans and applies straight away, so the PR is the only review. Every PR says exactly what the apply will create, change or destroy.

## Checks you can run

`terraform fmt -recursive`, `terraform init -backend=false` and `terraform validate`, all in `terraform/`. Nothing that needs credentials.
