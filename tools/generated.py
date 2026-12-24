import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def write_or_check(name, files):
    stale = False
    for path, made in files.items():
        data = made if isinstance(made, bytes) else made.encode()
        if path.exists() and path.read_bytes() == data:
            continue
        if "--check" in sys.argv[1:]:
            print(f"{path.relative_to(ROOT)} is stale; run: just generate {name}", file=sys.stderr)
            stale = True
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            print(f"wrote {path.relative_to(ROOT)}")
    if stale:
        sys.exit(1)
