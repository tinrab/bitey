import re
import sys
from pathlib import Path

inner = re.compile(r"\(([^()\[\]]*)\)|\[([^()\[\]]*)\]")
edges = re.compile(r"&&|\|\||[=!<>]=|(?<![-+*/%&|^<>])=|[,;{}]|\breturn\b|(?<![<])<(?![<])|(?<![->])>(?![>])|->|:")
bits = re.compile(r"(?<=[\w.]) *([&|^]) *(?=[\w.~!-])")
others = re.compile(r"(?<=[\w.]) *(<<|>>|[-+*/%]) *(?=[\w.~!&-])")


def mixed(part):
    used = set(bits.findall(part))
    return len(used) > 1 or bool(used and others.search(part))


def faults(text):
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r"(<<|>>|[-+*/%&|^])=", "=", text)
    found = []

    def look(part, at):
        for piece in edges.split(part):
            if mixed(piece):
                start = at + part.find(piece) + len(piece) - len(piece.lstrip())
                found.append((text[:start].count("\n") + 1, " ".join(piece.split())))

    left = text
    while (after := inner.sub(lambda m: (look(m.group(0)[1:-1], m.start() + 1), "_" * len(m.group(0)))[1], left)) != left:
        left = after
    at = 0
    for line in left.split(";"):
        look(line, at)
        at += len(line) + 1
    return found


bad = [(file, *fault) for folder in sys.argv[1:] for file in sorted(Path(folder).rglob("*.wgsl")) for fault in faults(file.read_text())]
for file, line, piece in bad:
    print(f"{file}:{line}: browsers want parentheses around the parts of `{piece}`", file=sys.stderr)
sys.exit(1 if bad else 0)
