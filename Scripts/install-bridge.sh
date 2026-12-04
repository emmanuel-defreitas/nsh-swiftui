#!/bin/bash
# Build the in-process adapter locally for the active Mac and Rust target.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(nsh --version)" in "nsh 0.7.1 "*) ;; *) echo "This bridge requires NSH 0.7.1." >&2; exit 1;; esac
crate="${2:-$PWD/Native}"
build="${3:-$PWD/.build/runtime}"
dest="${1:-$HOME/Library/Application Support/NSHUI/0.1}"
mkdir -p "$build" "$dest"
mkdir -p "$build/src"
cp "$crate"/Cargo.{toml,lock} "$build/"
cp "$crate"/src/*.rs "$build/src/"
original=$(cargo metadata --locked --format-version 1 --manifest-path "$build/Cargo.toml" --filter-platform "$(rustc -vV | sed -n 's/^host: //p')" | python3 -c 'import json,sys,pathlib; print(next(pathlib.Path(x["manifest_path"]).parent for x in json.load(sys.stdin)["packages"] if x["name"]=="nsh-platform-macos"))')
if [[ ! -d "$build/backend" ]]; then cp -R "$original" "$build/backend"; fi
cp "$original/src/app.rs" "$build/backend/src/app.rs"
patch -s -d "$build/backend" -p1 < Native/inline-root.patch
cat >> "$build/Cargo.toml" <<'TOML'

[patch.crates-io]
nsh-platform-macos = { path = "backend" }
TOML
if [[ -f "$crate/rich-scroll.patch" ]]; then
    base="$(dirname "$original")/nsh-base-0.7.1"
    if [[ ! -d "$build/base" ]]; then cp -R "$base" "$build/base"; fi
    cp "$base/src/rich_editor/view/mod.rs" "$build/base/src/rich_editor/view/mod.rs"
    patch -s -d "$build/base" -p1 < "$crate/rich-scroll.patch"
    echo 'nsh-base = { path = "base" }' >> "$build/Cargo.toml"
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build --offline --manifest-path "$build/Cargo.toml" --release
product="${CARGO_TARGET_DIR:-$build/target}/release/libnsh_swift_runtime.dylib"
output=$(mktemp "$dest/.nsh-runtime.XXXXXX")
trap 'rm -f "$output"' EXIT
cp "$product" "$output"
strip -x "$output"
codesign --force --sign - "$output"
mv -f "$output" "$dest/libnsh_swift_runtime.dylib"
echo "Installed local bridge in $dest"
