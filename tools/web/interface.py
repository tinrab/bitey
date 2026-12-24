import re
import sys
from pathlib import Path

IMPORTS, EXPORTS, FUNCTION = 2, 7, 0
OURS = "bitey_web_"


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def byte(self):
        self.at += 1
        return self.data[self.at - 1]

    def number(self):
        value = shift = 0
        while True:
            b = self.byte()
            value |= (b & 127) << shift
            shift += 7
            if b < 128:
                return value

    def text(self):
        size = self.number()
        self.at += size
        return self.data[self.at - size : self.at].decode()

    def limits(self):
        flags = self.number()
        self.number()
        if flags & 1:
            self.number()


def names(path):
    r = Reader(path.read_bytes())
    if r.data[:4] != b"\0asm":
        sys.exit(f"{path} is no WebAssembly module")
    r.at = 8
    imports, exports = set(), set()
    while r.at < len(r.data):
        section = r.byte()
        end = r.number() + r.at
        if section == IMPORTS:
            for _ in range(r.number()):
                r.text()
                name, kind = r.text(), r.byte()
                if kind == FUNCTION:
                    imports.add(name)
                    r.number()
                elif kind == 1:
                    r.byte()
                    r.limits()
                elif kind == 2:
                    r.limits()
                elif kind == 3:
                    r.byte()
                    r.byte()
                else:
                    r.byte()
                    r.number()
        if section == EXPORTS:
            for _ in range(r.number()):
                exports.add(r.text())
                r.byte()
                r.number()
        r.at = end
    return imports, exports


file, program, scripts, declared = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3]), Path(sys.argv[4])
imports, exports = names(file)
problems = [f"it exports no {program}_{end}" for end in ("open", "help") if f"{program}_{end}" not in exports]
given = set()
for script in ("system.js", "bitey.js"):
    given |= set(re.findall(r"^ {6}(?!env:)([a-z_]+): ", (scripts / script).read_text(), re.M))
asked = {n.removeprefix(OURS) for n in re.findall(rf'"({OURS}[a-z_]+)"', declared.read_text())}
problems += [f"the page has no {name}" for name in sorted(asked - given)]
problems += [f"nothing asks for {name}" for name in sorted(given - asked)]
problems += [f"the page has no {name}" for name in sorted(imports) if name.startswith(OURS) and name.removeprefix(OURS) not in asked]
if problems:
    sys.exit(f"{program}: " + "\n".join(problems))
others = sorted(n for n in imports if not n.startswith(OURS))
print(f"{program}: {file.stat().st_size} bytes, and the page answers all {len(imports) - len(others)} calls")
if others:
    print(f"these fail when they are called: {', '.join(others)}")
