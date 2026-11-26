#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
nsh check Module
mkdir -p .build
nsh build Module --release -o .build/module
out=Sources/Directory/FieldGuide
cp .build/module/{bundle.js,app.json,capabilities.json} "$out/"
python3 - <<'PY'
import json
from pathlib import Path
try:
    import tomllib
except ImportError:
    from pip._vendor import tomli as tomllib
catalog = Path("../../../../crates/config/src/locale/locales/locale_en.toml")
labels = {k.removeprefix("field."): v for k, v in tomllib.loads(catalog.read_text()).items() if k.startswith("field.")}
Path("Sources/Directory/Labels.json").write_text(json.dumps(labels, indent=2) + "\n")
PY
