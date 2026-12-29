---
paths:
  - "terraform/**"
  - "op.env"
---

# Terraform

- These changes **replace the server**, which means a few minutes of downtime for every app on it (it holds no data):
  - `terraform/cloud-init.yaml.tftpl`
  - `server_type`, `location`, `image`
  - the server's `ssh_keys`

  Put that at the top of the PR description.
- Renaming or moving a resource looks like destroy + create. Add a `moved` block instead.
- Keep the Hetzner firewall at zero inbound rules. All traffic arrives through the tunnel.
- Pin provider versions in `versions.tf`. Changing them means updating `.terraform.lock.hcl` for `linux_amd64`, `linux_arm64` and `darwin_arm64`.
- Run `terraform fmt -recursive` before committing. Comments explain why, not what.
