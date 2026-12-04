#!/usr/bin/env bash
# START_SHA identifies a reviewed commit already pushed to this repository.
set -euo pipefail
cd "$(dirname "$0")/../.."
repo="${GH_REPO:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
sha="${START_SHA:-$(git rev-parse HEAD)}"
default_branch="${DEFAULT_BRANCH:-dev}"
case "$default_branch" in dev|main) ;; *) echo "DEFAULT_BRANCH must be dev or main" >&2; exit 1 ;; esac
[[ "$sha" =~ ^[[:xdigit:]]{40}$ ]] || { echo "START_SHA must be a full commit SHA" >&2; exit 1; }

if [[ "${DRY_RUN:-}" = 1 ]]; then
  echo "Create missing main, next and dev at $sha in $repo; set default to $default_branch and enable auto-merge."
else
  # Prove the seed contains the workflows before making it a protected lane.
  gh api "repos/$repo/contents/.github/workflows/pr.yml?ref=$sha" --silent
  branches="$(gh api --paginate "repos/$repo/branches?per_page=100" --jq '.[].name')"
  for lane in main next dev; do
    if grep -Fxq "$lane" <<<"$branches"; then continue; fi
    gh api --silent -X POST "repos/$repo/git/refs" -f ref="refs/heads/$lane" -f sha="$sha"
  done
  gh api --silent -X PATCH "repos/$repo" -f default_branch="$default_branch" \
    -F allow_auto_merge=true -F allow_merge_commit=true -F allow_squash_merge=true
fi

GH_REPO="$repo" .github/scripts/apply-rulesets.sh apply
