#!/usr/bin/env bash
# Shared by the branch guard and release scripts on macOS and Linux.
# shellcheck disable=SC2034
CC_TYPES='feat|fix|chore|docs|ci|refactor|test|perf|build|style|revert|ai'

info() { printf '%s\n' "$*" >&2; }
ok() { info "$*"; }
die() { info "$*"; exit 1; }
need() {
  local tool
  for tool in "$@"; do command -v "$tool" >/dev/null || die "required tool missing: $tool"; done
}
repo_root() { git rev-parse --show-toplevel; }

# ── Version helpers ──────────────────────────────────────────────────────────

# Latest stable tag (vX.Y.Z, no suffix) or empty. Pure-numeric sort so it works
# with BSD sort too.
latest_tag() {
  git tag -l 'v[0-9]*' 2>/dev/null \
    | { grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true; } \
    | sed 's/^v//' \
    | sort -t. -k1,1n -k2,2n -k3,3n \
    | tail -1 \
    | sed 's/^/v/'
}

# Revision range of unreleased work ending at <to>: "vX.Y.Z..<to>", or just <to>
# when nothing has been tagged yet.
unreleased_range() {
  local to="${1:-HEAD}" tag
  tag="$(latest_tag)"
  if [ -n "$tag" ]; then printf '%s..%s' "$tag" "$to"; else printf '%s' "$to"; fi
}

is_semver() { grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' <<<"$1"; }
