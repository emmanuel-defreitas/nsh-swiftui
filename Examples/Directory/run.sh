#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
python3 Renderer/prepare.py
cargo build --locked --manifest-path Renderer/Cargo.toml
export NSHUI_BRIDGE_PATH="${CARGO_TARGET_DIR:-$PWD/Renderer/target}/debug/libdirectory_gpui.dylib"
exec swift run Directory
