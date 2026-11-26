"""Stage checksum-pinned GPUI sources in this demo's private build directory."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import urllib.request

root = Path(__file__).resolve().parent
build = root / ".build"
cache = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")) / "registry/cache"
build.mkdir(exist_ok=True)
for name, digest in {
    "gpui-fast": "4c5e62370ab67c28a7fcb865fa3521cc8dbcfbd52ed7bb38fa81e75db4ee4c30",
    "gpui-fast-macos": "fdd942d0efb252055a70d7ee8117e28e4327a58997b41899c8fac6ce46e757e4",
}.items():
    patch = (root / (name + ".patch")).read_bytes()
    stamp = hashlib.sha256(patch).hexdigest() + digest
    target = build / name
    marker = target / ".fieldguide-version"
    if marker.is_file() and marker.read_text() == stamp:
        continue
    archive_name = name + "-0.1.19.crate"
    with tempfile.TemporaryDirectory(dir=build) as temp:
        archive = next(cache.glob("*/" + archive_name), None)
        if archive is None:
            archive = Path(temp) / archive_name
            urllib.request.urlretrieve("https://static.crates.io/crates/" + name + "/" + archive_name, archive)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
            raise ValueError("Unexpected checksum for " + archive_name)
        subprocess.run(["tar", "-xf", str(archive), "-C", temp], check=True)
        staged = Path(temp) / (name + "-0.1.19")
        subprocess.run(["patch", "-s", "-p1"], input=patch, cwd=staged, check=True)
        (staged / marker.name).write_text(stamp)
        if target.exists():
            shutil.rmtree(target)
        staged.rename(target)
