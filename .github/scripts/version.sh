#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"
case "${1:-}" in
  check) version="$(cat VERSION)"; is_semver "$version" || die "VERSION must contain X.Y.Z" ;;
  set) is_semver "${2:-}" || die "expected X.Y.Z"; printf '%s\n' "$2" > VERSION ;;
  *) die "usage: version.sh check | set X.Y.Z" ;;
esac
