# Secrets

- Never run `terraform plan` or `apply` with real credentials, and never use the 1Password CLI (`op`). Credentials exist only in `terraform-deploy` on main.
- Never read, print or guess secret values. `op.env` holds 1Password references, not values.
- Never put a secret value in a file, commit, PR, issue, comment or log.
- Mark anything derived from a secret `sensitive` in Terraform. Plan output appears in public run summaries.
- If you see something that looks like a real secret anywhere in the repo or an issue, stop and say so (`needs-human`). Don't repeat it.
