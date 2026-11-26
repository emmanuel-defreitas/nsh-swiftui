#!/usr/bin/env python3
"""Stage two NSH Gallery examples at their verified v0.7.1 Git blob IDs."""
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha1
from pathlib import Path
from urllib.request import urlopen
import json
import re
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
for name in ("App.tsx", "nsh.json", "tsconfig.json"):
    shutil.copyfile(root / "Module" / name, gallery / name)
subprocess.run(["patch", "-s", "-d", str(gallery), "-p1", "-i", str(root / "Module/host.patch")], check=True)
out = root / "Sources/GalleryNotebook/GalleryModule"
subprocess.run(["nsh", "check", str(gallery)], check=True)
subprocess.run(["nsh", "build", str(gallery), "--release", "--out", str(out)], check=True)
for name in ("bundle.js.map", "bundle.nshc"):
    (out / name).unlink(missing_ok=True)
# Use the same twelve photographs as the gallery. Keep their bytes in the
# developer's local build; the source package does not redistribute the images.
photos = (gallery.parent / "nsh-gallery-ui/photos.ts").read_text()
mapping = re.findall(r'^  (\w+): "([\w-]+)",$', photos, re.MULTILINE)
if len(mapping) != 12:
    raise ValueError("Unexpected gallery photo map")


def photo(entry):
    name, media = entry
    cache = root / ".build/photos" / (name + ".jpg")
    cache.parent.mkdir(parents=True, exist_ok=True)
    if not cache.exists():
        tmp = cache.with_suffix(".download")
        subprocess.run(["curl", "-fsSL", "--retry", "2", "-o", str(tmp),
                        f"https://pbs.twimg.com/media/{media}?format=jpg&name=medium"], check=True)
        if not tmp.read_bytes().startswith(b"\xff\xd8"):
            raise ValueError(f"Expected JPEG for {name}")
        tmp.replace(cache)
    shutil.copyfile(cache, out / "assets/photos" / cache.name)


(out / "assets/photos").mkdir(parents=True, exist_ok=True)
with ThreadPoolExecutor(6) as pool:
    list(pool.map(photo, mapping))
shutil.copyfile(stage / "LICENSE-APACHE", out / "LICENSE-APACHE")
try:
    import tomllib
except ImportError:
    from pip._vendor import tomli as tomllib
catalog = root.parents[3] / "crates/config/src/locale/locales/locale_en.toml"
strings = tomllib.loads(catalog.read_text())
labels = {k.removeprefix("notebook."): v for k, v in strings.items() if k.startswith("notebook.")}
(out.parent / "Labels.json").write_text(json.dumps(labels, indent=2) + "\n")
