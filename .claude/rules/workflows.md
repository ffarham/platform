---
paths:
  - ".github/**"
---

# GitHub workflows

- The Claude GitHub App has no `workflows` permission, so agents can't push changes under `.github/workflows/`. If an issue needs one, say so and label it `needs-human` rather than planning it.
- Secrets reach only jobs running from `main`, through environments (`production`, `agents`) that accept `main` only. So:
  - never use `pull_request_target`
  - never give secrets to jobs triggered by pull requests
  - never check out PR code in a job that has secrets, except read-only review that never runs that code
  - never add repo-level secrets
- Agent jobs restore `CLAUDE.md` and `.claude/` from `main` before Claude runs, so a PR can't change the instructions it's reviewed under. Keep that step in every agent job.
- Give each job the narrowest `permissions:` it needs. Set `persist-credentials: false` on checkouts in agent jobs.
- Pin every action to a full commit SHA, with the version in a comment.
- Run `actionlint` on changed workflows if it's available.
