#!/usr/bin/env bash
# Release pipeline: dev -> next -> release/vX.Y.Z -> main. Each subcommand is one
# CI step, so anything the workflows do can be reproduced locally with `make`.
# The model is documented in .github/WORKFLOW.md.
#
#   bootstrap-lanes     create origin/next and origin/dev when missing
#   promote-pr          open or refresh the dev -> next PR           (env VERSION, BUMP)
#   cut-release         cut or refresh release/v<VERSION> from next   (env VERSION)
#   release-pr          open or refresh the draft release PR into main (env BRANCH)
#   tag-release         tag HEAD as v<project version> and publish the GitHub Release
#   delete-branch       delete a remote branch, tolerating one already gone (env BRANCH)
#   sync-lanes          merge main back into next and dev through PRs
#   release-notes       print "- subject" lines for RANGE (default origin/main..HEAD)
#
# Environment: TRUNK (main), GH_REPO, VERSION, BUMP, BRANCH, RANGE,


set -euo pipefail

SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$SCRIPTS/lib.sh"
cd "$(repo_root)"

TRUNK="${TRUNK:-main}"
GH_REPO="${GH_REPO:-$(git config --get remote.origin.url 2>/dev/null | sed -E 's,.*github\.com[:/],,; s,\.git$,,')}"
export GH_REPO

branch_exists() { git ls-remote --exit-code --heads origin "$1" >/dev/null 2>&1; }

open_pr_number() { # open_pr_number <base> <head>
  gh pr list --base "$1" --head "$2" --state open --json number --jq '.[0].number // empty'
}

cmd_bootstrap_lanes() {
  local ver src
  git fetch --quiet --force --tags origin "+refs/heads/$TRUNK:refs/remotes/origin/$TRUNK"
  if branch_exists next; then echo "origin/next already exists"
  else
    git push origin "refs/remotes/origin/$TRUNK:refs/heads/next"
    echo "created origin/next from $TRUNK"
  fi
  if branch_exists dev; then echo "origin/dev already exists"
  else
    ver="$(git ls-remote --heads origin 'release/v*' \
      | awk '{print $2}' | sed 's|refs/heads/release/v||' \
      | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
      | sort -t. -k1,1n -k2,2n -k3,3n | tail -1 || true)"
    if [ -n "$ver" ]; then src="release/v$ver"; else src="$TRUNK"; fi
    git fetch --quiet origin "+refs/heads/$src:refs/remotes/origin/$src"
    git push origin "refs/remotes/origin/$src:refs/heads/dev"
    echo "created origin/dev from $src"
  fi
}

cmd_promote_pr() {
  : "${VERSION:?VERSION is required}"
  local bump="${BUMP:-patch}" ahead stat notes body num
  git fetch --quiet --force origin "+refs/heads/dev:refs/remotes/origin/dev" "+refs/heads/next:refs/remotes/origin/next"
  ahead="$(git rev-list --count origin/next..origin/dev)"
  if [ "$ahead" -eq 0 ]; then echo "dev is not ahead of next: nothing to promote"; return 0; fi

  if git diff --quiet origin/next origin/dev; then echo "no changes to promote"; return 0; fi
  stat="$(git diff --shortstat origin/next...origin/dev)"
  notes="$("$SCRIPTS/changelog.sh" section "$VERSION" origin/dev | sed '1,2d')"
  body="$(mktemp)"
  {
    printf 'Promote **v%s** (`%s` bump, %s commits ahead of `next`).\n' "$VERSION" "$bump" "$ahead"
    printf '<!-- release: v%s -->\n\n' "$VERSION"
    printf '%s\n\n' "${stat:-0 files changed}"
    printf '## Changes\n\n%s\n' "$notes"
  } > "$body"

  num="$(open_pr_number next dev)"
  if [ -n "$num" ]; then
    gh pr edit "$num" --title "chore: promote v$VERSION to next" --body-file "$body"
    echo "refreshed promote PR #$num"
  else
    gh pr create --base next --head dev --title "chore: promote v$VERSION to next" --body-file "$body"
    num="$(open_pr_number next dev)"
    echo "opened promote PR #$num"
  fi
  rm -f "$body"
  gh pr merge "$num" --auto --merge
}

cmd_cut_release() {
  local existing version="${VERSION:-}" body branch
  git fetch --quiet --force origin "+refs/heads/next:refs/remotes/origin/next" "+refs/heads/$TRUNK:refs/remotes/origin/$TRUNK"
  if git diff --quiet "origin/$TRUNK" origin/next; then
    echo "next and $TRUNK have the same tree: nothing to cut"; return 0
  fi

  existing="$(gh pr list --base "$TRUNK" --state open --json headRefName \
    --jq '[.[] | select(.headRefName | test("^release/v[0-9]"))] | .[0].headRefName // empty')"
  if [ -n "$existing" ]; then
    version="${existing#release/v}"
    echo "in-flight $existing: refreshing at v$version"
  elif [ -z "$version" ]; then
    # 1) the version recorded on the most recently merged promote PR
    body="$(gh pr list --base next --head dev --state merged --limit 1 --json body --jq '.[0].body // empty')"
    version="$(printf '%s' "$body" | sed -n 's/.*<!-- release: v\([0-9][0-9.]*\) -->.*/\1/p')"
    # 2) otherwise compute it from the Conventional Commits on next
    if [ -z "$version" ]; then version="$("$SCRIPTS/semver.sh" next auto origin/next)"; fi
  fi
  is_semver "$version" || die "could not determine a valid VERSION to cut (got '$version')"

  branch="release/v$version"
  if git fetch --quiet origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2>/dev/null; then
    git checkout --quiet -B "$branch" "origin/$branch"
    git merge --quiet --no-edit origin/next
  else
    git checkout --quiet -B "$branch" origin/next
  fi

  "$SCRIPTS/version.sh" set "$version"
  "$SCRIPTS/changelog.sh" update "$version" origin/next
  git add -- VERSION CHANGELOG.md
  if git diff --cached --quiet; then echo "version files already at $version"
  else git commit --quiet -m "chore(release): open v$version"; fi
  git push --quiet -u origin "$branch"
  echo "updated $branch"
}

cmd_release_pr() {
  local branch="${BRANCH:-$(git rev-parse --abbrev-ref HEAD)}" version notes body num cl
  version="${branch#release/v}"
  git fetch --quiet origin "$TRUNK:refs/remotes/origin/$TRUNK" "$branch:refs/remotes/origin/$branch"

  cl="$(mktemp)"
  git show "origin/$branch:CHANGELOG.md" > "$cl" 2>/dev/null || : > "$cl"
  notes="$(CHANGELOG="$cl" "$SCRIPTS/changelog.sh" extract "$version" 2>/dev/null || true)"
  rm -f "$cl"
  [ -n "$notes" ] || notes="$(RANGE="origin/$TRUNK..origin/$branch" cmd_release_notes)"

  body="$(mktemp)"
  {
    printf 'Release **v%s**.\n\n## Changes\n\n%s\n' "$version" "$notes"
    printf '\n---\nRefreshed automatically whenever `%s` is updated from `next`.\n' "$branch"
  } > "$body"

  num="$(open_pr_number "$TRUNK" "$branch")"
  if [ -n "$num" ]; then
    gh pr edit "$num" --body-file "$body"
    echo "refreshed release PR #$num"
  else
    gh pr create --draft --base "$TRUNK" --head "$branch" --title "release: v$version" --body-file "$body"
  fi
  rm -f "$body"
}

cmd_tag_release() {
  local version tag notes
  "$SCRIPTS/version.sh" check
  version="$(cat VERSION)"
  tag="v$version"
  if git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null; then
    git fetch --quiet origin "refs/tags/$tag"
    [ "$(git rev-parse 'FETCH_HEAD^{commit}')" = "$(git rev-parse HEAD)" ] || die "$tag points to another commit"
    if gh release view "$tag" >/dev/null 2>&1; then echo "$tag already released"; return; fi
  else
    [ "$?" -eq 2 ] || die "cannot read remote tags"
  fi
  notes="$(mktemp)"
  "$SCRIPTS/changelog.sh" extract "$version" > "$notes" 2>/dev/null || : > "$notes"
  if [ -s "$notes" ]; then
    gh release create "$tag" --target "$(git rev-parse HEAD)" --title "$tag" --notes-file "$notes"
  else
    gh release create "$tag" --target "$(git rev-parse HEAD)" --title "$tag" --generate-notes
  fi
  rm -f "$notes"
  echo "released $tag"
}

cmd_delete_branch() {
  : "${BRANCH:?BRANCH is required}"
  is_semver "${BRANCH#release/v}" && [[ "$BRANCH" = release/v* ]] || die "expected release/vX.Y.Z"
  if git ls-remote --exit-code --heads origin "refs/heads/$BRANCH" >/dev/null; then
    git push origin --delete "$BRANCH"
  else
    [ "$?" -eq 2 ] || die "cannot read remote branches"
  fi
}

cmd_sync_lanes() {
  local lane head body num
  cmd_bootstrap_lanes
  git fetch --quiet --force origin \
    "+refs/heads/$TRUNK:refs/remotes/origin/$TRUNK" \
    "+refs/heads/next:refs/remotes/origin/next" \
    "+refs/heads/dev:refs/remotes/origin/dev"
  for lane in next dev; do
    head="chore/sync-main-into-$lane"
    git checkout --quiet -B "$head" "origin/$lane"
    if git merge-base --is-ancestor "origin/$TRUNK" HEAD; then
      echo "$lane already contains $TRUNK"; continue
    fi
    git merge --quiet --no-edit "origin/$TRUNK"
    git push --force-with-lease --quiet -u origin "$head"
    body="$(mktemp)"
    printf 'Sync **%s** into `%s` after the production release.\n' "$TRUNK" "$lane" > "$body"
    num="$(open_pr_number "$lane" "$head")"
    if [ -n "$num" ]; then
      gh pr edit "$num" --title "chore: sync main into $lane" --body-file "$body"
      echo "refreshed sync PR #$num into $lane"
    else
      gh pr create --base "$lane" --head "$head" --title "chore: sync main into $lane" --body-file "$body"
      num="$(open_pr_number "$lane" "$head")"
      echo "opened sync PR #$num into $lane"
    fi
    rm -f "$body"
    gh pr merge "$num" --auto --merge
  done
}

cmd_release_notes() {
  git log --no-merges --reverse --pretty='- %s' "${RANGE:-origin/$TRUNK..HEAD}" | grep . \
    || echo '- _Nothing merged yet._'
}

main() {
  local cmd="${1:-}"; [ "$#" -gt 0 ] && shift
  case "$cmd" in
    bootstrap-lanes) cmd_bootstrap_lanes ;;
    promote-pr)      cmd_promote_pr ;;
    cut-release)     cmd_cut_release ;;
    release-pr)      cmd_release_pr ;;
    tag-release)     cmd_tag_release ;;
    delete-branch)   cmd_delete_branch ;;
    sync-lanes)      cmd_sync_lanes ;;
    release-notes)   cmd_release_notes ;;
    *) sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; [ -z "$cmd" ] || exit 2 ;;
  esac
}

main "$@"
