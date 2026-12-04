#!/usr/bin/env bash
# Validate a pull request's base branch, head branch name and title.
#
#   BASE=dev HEAD=feat/add-parser TITLE='feat: add parser' .github/scripts/pr-guard.sh
#
# Rules (see .github/WORKFLOW.md):
#   -> main            only from release/vX.Y.Z, and X.Y.Z must equal the project version
#   -> dev, release/*  head <type>/<slug>, title is a Conventional Commit
#   -> next            only from dev (or chore/sync-main-into-next)
#   -> <type>/<slug>   stacked PR: base and head are both <type>/<slug>, title is conventional
#   dependabot/*       accepted for verified Dependabot PRs into dev
#
# TRUNK (default main) names the production branch.

set -euo pipefail

# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$(repo_root)"

: "${BASE:?BASE is required}" "${HEAD:?HEAD is required}"
TITLE="${TITLE-}"
TRUNK="${TRUNK:-main}"

BRANCH_RE="^($CC_TYPES)/[a-z0-9][a-z0-9._-]*\$"
TITLE_RE="^($CC_TYPES)(\\([a-z0-9._/-]+\\))?!?: .+"

branch_ok() { grep -Eq "$BRANCH_RE" <<<"$1"; }
title_ok()  { grep -Eq "$TITLE_RE" <<<"$TITLE"; }

need_branch() { branch_ok "$2" || die "$1 must be <type>/<slug> where type is one of $CC_TYPES (got '$2')"; }
need_title()  { title_ok || die "PR title must read '<type>(scope)!: summary' with type one of $CC_TYPES (got '$TITLE')"; }

case "$BASE" in
  "$TRUNK"|next)
    [ "${SAME_REPO:-true}" = true ] || die "protected lanes require a branch from this repository"
    ;;
esac

if [[ "$BASE" = dev && "$HEAD" = dependabot/* && "${PR_AUTHOR:-}" = 'dependabot[bot]' && "${SAME_REPO:-true}" = true ]]; then
  exit 0
fi

case "$BASE" in
  "$TRUNK")
    grep -Eq '^release/v[0-9]+\.[0-9]+\.[0-9]+$' <<<"$HEAD" \
      || die "$TRUNK only accepts PRs from release/vX.Y.Z (got '$HEAD')"
    [ "release/v$(cat VERSION)" = "$HEAD" ] || die "release branch must match VERSION"
    "$(dirname "${BASH_SOURCE[0]}")/version.sh" check
    ;;
  dev|release/v*)
    need_branch "branch" "$HEAD"
    need_title
    ;;
  next)
    [ "$HEAD" = dev ] || [ "$HEAD" = chore/sync-main-into-next ] \
      || die "next only accepts PRs from dev (got '$HEAD')"
    ;;
  */*)
    need_branch "stack base" "$BASE"
    need_branch "branch" "$HEAD"
    need_title
    ;;
  *)
    die "$BASE is not a valid base: target $TRUNK, next, dev, or a <type>/<slug> branch"
    ;;
esac

echo "guard passed: $HEAD -> $BASE"
