import http.server
import json
import shutil
import sys
from pathlib import Path

PARTS = Path(__file__).resolve().parents[2] / "pkg/web"


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript",
        ".wasm": "application/wasm",
    }

    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


def engine(folder):
    into = Path(folder) / "bitey"
    into.mkdir(parents=True, exist_ok=True)
    for script in sorted((PARTS / "js").glob("*.js")):
        shutil.copyfile(script, into / script.name)


def index(folder, prefix=""):
    folder = Path(folder)
    rows = []
    for file in sorted(f for f in (folder / "assets").rglob("*") if f.is_file()):
        name = file.relative_to(folder).as_posix()
        size = file.stat().st_size
        rows.append([f"{prefix}{name}", size, 0, name] if prefix else [name, size, int(file.stat().st_mtime) * 1000])
    (folder / "files.json").write_text(json.dumps(rows, indent=0) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: pages.py FOLDER")
    engine(sys.argv[1])
    index(sys.argv[1])
