#!/usr/bin/env bash
# Applies .github/settings/environments.json to this repo through the GitHub
# API. Run by the github-settings workflow on merge to main; needs GH_TOKEN
# with Administration: Read and write on the repo.
#
#   apply-github-settings.sh           apply the file
#   apply-github-settings.sh --check   report drift only; exit 1 if any
#
# Each listed environment is set to exactly what the file says: reviewers
# (GitHub usernames) and the branches allowed to deploy to it. Environments
# that exist on GitHub but not in the file are reported, never deleted.

set -euo pipefail

FILE=".github/settings/environments.json"
REPO="${GITHUB_REPOSITORY:?set GITHUB_REPOSITORY, e.g. ffarham/platform}"
MODE="${1:-apply}"
drift=0

note() { echo "  $*"; }

for env in $(jq -r '.environments | keys[]' "$FILE"); do
  echo "Environment: $env"
  want_reviewers=$(jq -c --arg e "$env" '.environments[$e].reviewers | sort' "$FILE")
  want_branches=$(jq -c --arg e "$env" '.environments[$e].deployment_branches | sort' "$FILE")

  current=$(gh api "repos/$REPO/environments/$env" 2>/dev/null || echo '{}')
  have_reviewers=$(echo "$current" | jq -c '[.protection_rules[]? | select(.type == "required_reviewers") | .reviewers[].reviewer.login] | sort')
  have_branches=$(gh api "repos/$REPO/environments/$env/deployment-branch-policies" --jq '[.branch_policies[].name] | sort' 2>/dev/null || echo '[]')

  if [ "$current" = '{}' ]; then
    note "missing on GitHub"; drift=1
  fi
  if [ "$want_reviewers" != "$have_reviewers" ]; then
    note "reviewers: GitHub has $have_reviewers, file says $want_reviewers"; drift=1
  fi
  if [ "$want_branches" != "$have_branches" ]; then
    note "branches: GitHub has $have_branches, file says $want_branches"; drift=1
  fi

  [ "$MODE" = "--check" ] && continue

  # Usernames → user IDs, which is what the API takes.
  reviewers=$(echo "$want_reviewers" | jq -r '.[]' | while read -r login; do
    gh api "users/$login" --jq '{type: "User", id: .id}'
  done | jq -sc '.')

  jq -n --argjson reviewers "$reviewers" '{
    reviewers: $reviewers,
    prevent_self_review: false,
    deployment_branch_policy: {protected_branches: false, custom_branch_policies: true}
  }' | gh api -X PUT "repos/$REPO/environments/$env" --input - > /dev/null

  # Make the allowed branches match the file exactly.
  policies=$(gh api "repos/$REPO/environments/$env/deployment-branch-policies" --jq '.branch_policies')
  for name in $(echo "$want_branches" | jq -r '.[]'); do
    if ! echo "$policies" | jq -e --arg n "$name" 'any(.[]; .name == $n)' > /dev/null; then
      gh api -X POST "repos/$REPO/environments/$env/deployment-branch-policies" \
        -f name="$name" -f type=branch > /dev/null
      note "allowed branch $name"
    fi
  done
  echo "$policies" | jq -r --argjson want "$want_branches" '.[] | select(.name as $n | $want | index($n) | not) | "\(.id) \(.name)"' |
    while read -r id name; do
      gh api -X DELETE "repos/$REPO/environments/$env/deployment-branch-policies/$id"
      note "removed branch $name"
    done
  note "applied"
done

# Environments on GitHub that the file doesn't mention.
for env in $(gh api "repos/$REPO/environments" --jq '.environments[].name'); do
  if ! jq -e --arg e "$env" '.environments | has($e)' "$FILE" > /dev/null; then
    echo "Environment $env exists on GitHub but not in $FILE (left alone)"
    drift=1
  fi
done

if [ "$MODE" = "--check" ] && [ "$drift" = 1 ]; then
  exit 1
fi
