#!/usr/bin/env python3
"""Builds the website into build/web, ready to upload.

    python3 tool/build_web.py

Beyond `flutter build web` this compiles the voice detector for its web
worker, copies the database engine, removes what a browser never asks for, and
compresses the rest in advance. Needs flutter on the PATH; uses the brotli
module if it is installed."""
import gzip
import hashlib
import json
import pathlib
import shutil
import subprocess
from urllib.parse import unquote, urlparse

try:
    import brotli
except ImportError:
    brotli = None
    print("No brotli module (pip install brotli): only gzip copies are made.")

root = pathlib.Path(__file__).resolve().parent.parent
out = root / "build/web"
stage = root / "build/web_parts"


def run(*command):
    subprocess.run(command, cwd=root, check=True)


def package(name):
    config = json.loads((root / ".dart_tool/package_config.json").read_text())
    uri = next(p["rootUri"] for p in config["packages"] if p["name"] == name)
    return pathlib.Path(unquote(urlparse(uri).path))


run("flutter", "pub", "get")
shutil.rmtree(stage, ignore_errors=True)
(stage / "voice").mkdir(parents=True)

# The voice engine: its loader, then the two wrappers used, each kept to itself.
sherpa = package("sherpa_onnx_web") / "assets"
engine = (sherpa / "sherpa-onnx-wasm-web.js").read_text()
for file, name in (("sherpa-onnx-kws.js", "Kws"), ("sherpa-onnx-vad.js", "createVad")):
    engine += "\n;(() => {" + (sherpa / file).read_text() + f"\nself.{name} = {name};}})();\n"
(stage / "voice/engine.js").write_text(engine)
shutil.copy(sherpa / "sherpa-onnx-wasm-web.wasm", stage / "voice/engine.wasm")
shutil.copy(root / "web/voice/worker.js", stage / "voice/worker.js")
# Not speaker.onnx: the engine's web build cannot tell voices apart.
for name in ("encoder.onnx", "decoder.onnx", "joiner.onnx", "vad.onnx", "tokens.txt", "keywords.txt"):
    shutil.copy(root / "assets/voice" / name, stage / "voice" / name)
run("dart", "compile", "js", "-O2", "--no-source-maps", "-o", str(stage / "voice/detector.js"),
    "lib/features/active_workout/presentation/voice/voice_worker_main.dart")
(stage / "voice/detector.js.deps").unlink(missing_ok=True)

# The database. Both files come with drift, and must match its version.
drift = package("drift")
wasm = drift / "extension/devtools/build/sqlite3.wasm"
hashes = (package("sqlite3") / "lib/src/hook/asset_hashes.dart").read_text()
if f"'sqlite3.wasm': '{hashlib.sha256(wasm.read_bytes()).hexdigest()}'" not in hashes:
    raise SystemExit("drift's sqlite3.wasm is for another sqlite3 version; get the right one "
                     "from github.com/simolus3/sqlite3.dart/releases")
shutil.copy(wasm, stage / "sqlite3.wasm")
shutil.copy(drift / "drift_worker.js", stage / "drift_worker.js")

digest = hashlib.sha256()
for file in sorted(p for p in stage.rglob("*") if p.is_file()):
    digest.update(file.name.encode() + file.read_bytes())
version = digest.hexdigest()[:12]

shutil.rmtree(out, ignore_errors=True)
run("flutter", "build", "web", "--release", "--wasm", "--no-web-resources-cdn",
    "--web-content-hash", f"--dart-define=FILES_VERSION={version}")
shutil.copytree(stage, out, dirs_exist_ok=True)

# Never asked for in a browser.
for pattern in ("assets/assets/voice*", "assets/packages/sherpa_onnx_web*", "canvaskit/webparagraph",
                "canvaskit/*.symbols", "canvaskit/*/*.symbols", "canvaskit/wimp*", "**/*.map",
                "precache_manifest.json", "assets/NOTICES*.map"):
    for path in out.glob(pattern):
        shutil.rmtree(path) if path.is_dir() else path.unlink()

# The renderer has no version in its file names, so its folder gets one.
digest = hashlib.sha256()
for file in sorted((out / "canvaskit").rglob("*.wasm")):
    digest.update(file.read_bytes())
renderer = f"canvaskit-{digest.hexdigest()[:12]}"
(out / "canvaskit").rename(out / renderer)
boot = out / "flutter_bootstrap.js"
boot.write_text(boot.read_text().replace("__RENDERER__", renderer).replace("__FILES_VERSION__", version))

for file in [p for p in out.rglob("*") if p.is_file()]:
    if file.suffix not in {".js", ".mjs", ".wasm", ".onnx", ".bin", ".ttf", ".otf", ".json"}:
        continue
    data = file.read_bytes()
    if len(data) < 1024:
        continue
    copies = {".gz": gzip.compress(data, 9, mtime=0)}
    if brotli:
        copies[".br"] = brotli.compress(data, quality=11, lgwin=24)
    for suffix, packed in copies.items():
        if len(packed) < len(data) * 0.95:
            file.with_name(file.name + suffix).write_bytes(packed)

total = sum(p.stat().st_size for p in out.rglob("*") if p.is_file())
print(f"build/web is ready: {total / 1e6:.0f} MB with compressed copies.")
