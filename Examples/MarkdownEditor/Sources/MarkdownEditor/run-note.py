"""Execute a single local note on an explicit Run or Test action."""
import json
import os
from pathlib import Path
import selectors
import shutil
import signal
import subprocess
import sys
import tempfile
import time

OUTPUT_LIMIT = 64 * 1024
TIME_LIMIT = 60


def command_steps(language, test, source):
    if language == "swift" and test:
        Path("Package.swift").write_text(
            '// swift-tools-version: 5.10\nimport PackageDescription\n'
            'let package = Package(name: "Note", targets: [.testTarget(name: "NoteTests", path: "Tests")])\n'
        )
        Path("Tests").mkdir()
        Path("Tests/NoteTests.swift").write_text(source)
        return [["swift", "test"]]
    names = {"swift": "note.swift", "rust": "note.rs", "javascript": "note.mjs", "python": "note.py"}
    name = names[language]
    Path(name).write_text(source)
    if language == "rust":
        flags = ["--test"] if test else []
        return [["rustc", "--edition=2024", *flags, name, "-o", "note"], ["./note"]]
    if language == "python":
        return [[sys.executable, "-m", "unittest", "-v", "note"]] if test else [[sys.executable, name]]
    if language == "javascript":
        return [["node", "--test", name]] if test else [["node", name]]
    return [["swift", name]]


def execute(argv, deadline, remaining):
    with subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          stdin=subprocess.DEVNULL, start_new_session=True) as process:
        try:
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while True:
                    wait = deadline - time.monotonic()
                    if wait <= 0 or not selector.select(wait):
                        raise TimeoutError("Stopped after 60 seconds.")
                    chunk = os.read(process.stdout.fileno(), min(8192, remaining + 1))
                    if not chunk:
                        break
                    sys.stdout.buffer.write(chunk[:remaining])
                    remaining -= len(chunk)
                    if remaining < 0:
                        raise ValueError("Stopped after 64 KiB of output.")
            return process.wait(timeout=max(0, deadline - time.monotonic())), remaining
        finally:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass


def main():
    language, action = sys.argv[1:]
    source = sys.stdin.read()
    if language == "json":
        value = json.loads(source)
        output = "Valid JSON." if action == "test" else json.dumps(value, indent=2, ensure_ascii=False)
        print(output[:OUTPUT_LIMIT])
        if len(output) > OUTPUT_LIMIT:
            print("Output truncated.")
        return 0
    # GUI apps may start with only the system PATH. Include common local toolchains.
    paths = [os.environ.get("PATH", os.defpath), str(Path.home() / ".cargo/bin"), "/opt/homebrew/bin", "/usr/local/bin"]
    os.environ["PATH"] = os.pathsep.join(paths)
    with tempfile.TemporaryDirectory(prefix="nsh-code-") as folder:
        os.chdir(folder)
        remaining = OUTPUT_LIMIT
        deadline = time.monotonic() + TIME_LIMIT
        for argv in command_steps(language, action == "test", source):
            if not shutil.which(argv[0]):
                raise ValueError(f"{argv[0]} is required for this note.")
            status, remaining = execute(argv, deadline, remaining)
            if status:
                return status
        return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, TimeoutError, subprocess.TimeoutExpired) as error:
        print(f"\n{error}", file=sys.stderr)
        sys.exit(1)
