#!/usr/bin/env python3
"""Stage the NSH block editor at its verified v0.7.1 Git blob IDs."""
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha1, sha256
from pathlib import Path
from urllib.request import urlopen
import json
import shutil
import subprocess

root = Path(__file__).resolve().parent
stage = root / ".build/gallery-source"
revision = "f78eace7af23a9c1c72605c7ee46204f57f3e8e6"
files = json.loads((root / "Module/upstream.json").read_text())


def fetch(item):
    name, expected = item
    cache = root / ".build/upstream" / name
    if not cache.exists():
        url = f"https://raw.githubusercontent.com/longbridge/nsh/{revision}/{name}"
        with urlopen(url, timeout=30) as response:
            data = response.read()
        cache.parent.mkdir(parents=True, exist_ok=True)
        cache.write_bytes(data)
    data = cache.read_bytes()
    if sha1(f"blob {len(data)}\0".encode() + data).hexdigest() != expected:
        raise ValueError(f"Invalid upstream file: {name}")
    target = stage / name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(cache, target)


with ThreadPoolExecutor(8) as pool:
    list(pool.map(fetch, files.items()))
gallery = stage / "examples/gallery"
for name in ("App.tsx", "Note.ts", "NoteSplit.tsx", "NoteImage.tsx", "nsh.json", "tsconfig.json"):
    shutil.copyfile(root / "Module" / name, gallery / name)
subprocess.run(["patch", "-s", "-d", str(gallery), "-p1", "-i", str(root / "Module/host.patch")], check=True)
out = root / "Sources/MarkdownEditor/GalleryModule"
subprocess.run(["nsh", "check", str(gallery)], check=True)
subprocess.run(["nsh", "build", str(gallery), "--release", "--out", str(out)], check=True)
for name in ("bundle.js.map", "bundle.nshc"):
    (out / name).unlink(missing_ok=True)
shutil.copyfile(stage / "LICENSE-APACHE", out / "LICENSE-APACHE")

# Both panes share one AppKit runtime. It includes the compiled Rust code-note root.
installer = root.parents[1] / "Scripts/install-bridge.sh"
renderer = root / "Renderer"
runtime = root / "Sources/MarkdownEditor/NotesRuntime"
build = root / ".build/runtime"
stamp = build / "inputs.sha256"
digest = sha256(subprocess.check_output(["rustc", "-vV"]))
for path in [installer, root.parents[1] / "Native/inline-root.patch", renderer / "Cargo.toml",
             renderer / "Cargo.lock", renderer / "rich-scroll.patch", *sorted((renderer / "src").glob("*.rs"))]:
    digest.update(path.name.encode() + b"\0" + path.read_bytes())
if (not (runtime / "libnsh_swift_runtime.dylib").exists() or not stamp.exists()
        or stamp.read_text() != digest.hexdigest()):
    subprocess.run(["bash", installer, runtime, renderer, build], check=True)
    stamp.write_text(digest.hexdigest())
