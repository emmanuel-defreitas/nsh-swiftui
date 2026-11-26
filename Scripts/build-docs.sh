#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift package dump-symbol-graph
xcrun docc convert Sources/NSHUI/NSHUI.docc \
    --additional-symbol-graph-dir .build/out/symbolgraph \
    --fallback-display-name NSHUI --fallback-bundle-identifier local.nshui \
    --output-path .build/NSHUI.doccarchive --warnings-as-errors
echo "Documentation: $PWD/.build/NSHUI.doccarchive"
