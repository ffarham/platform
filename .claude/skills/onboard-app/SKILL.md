---
name: onboard-app
description: Route a new public hostname through the tunnel to an app on the server. Use when an issue asks to onboard, expose or add a hostname for a project.
---

# Onboard an app

1. **Pick a port.** List the ports already in `apps` in `terraform/terraform.tfvars` and choose one that's free. Apps so far use 81xx.
2. **Add the entry** to `apps`:
   ```hcl
   my-app-api = {
     hostname = "api.example.com"
     port     = 8104
     zone_id  = "<zone id>"   # only if the hostname isn't on farhamahmad.com
   }
   ```
   A hostname on another domain also needs that zone in the Cloudflare API token's DNS permissions. Say so in the PR; only Farham can change the token.
3. **Check for an existing DNS record.** If the hostname already has a record Terraform doesn't manage, the apply fails on the duplicate. Say so in the PR so Farham can delete it first.
4. **Run** `terraform fmt -recursive`.
5. **Describe the effect** in the PR: one DNS record and one tunnel route added, and nothing replaced. Until the app is deployed, the hostname returns 502.
6. **Note the app repo's side:** its compose file publishes the port on `127.0.0.1` only, and its CI deploys over SSH through the tunnel as `deploy`.
