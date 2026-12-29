---
name: terraform-change
description: Make and describe any change under terraform/ safely. Use when implementing or reviewing an issue that touches Terraform.
---

# Make a Terraform change

1. **Find the effect before editing.** For each resource you'll touch, decide whether the change is in place, a replacement, or a destroy. In `hcloud_server`, `user_data` (cloud-init), `server_type`, `location`, `image` and `ssh_keys` all force a replacement.
2. **Prefer in-place changes.** If something must be renamed, add a `moved` block so Terraform doesn't destroy and recreate it.
3. **Keep secrets out of plan output.** Wrap anything built from a secret in `sensitive()`, or mark the variable or output `sensitive = true`.
4. **Keep the comment style.** Explain why, briefly. Don't narrate what the code does.
5. **Check locally:** `terraform fmt -recursive`, `terraform init -backend=false`, `terraform validate`. Never plan or apply.
6. **Write the PR's "Effect on deploy" section**, listing what's created, changed, replaced and destroyed. A server replacement goes first, with the downtime it causes.
7. **Update `README.md`** if setup, architecture or a manual step changes.
