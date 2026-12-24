import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

MOST = 140
STEP = "    "
OPEN = {"(": ")", "[": "]", "{": "}"}
GENERATED = re.compile(r"((^|/)package|webgpu/api|asset/builtin|sdl/api|shaders/shaders|web/codes|math/vectors[\w/]*|math/matrices_\w+)\.blood$")
DECLARED = re.compile(r"^(@.*?\s)?((pub|priv)\s+)?(linear\s+)?(struct|enum|service|trait|impl|layer|bundle|fn|test)\b")
CONSTANT = re.compile(r"^(?:(?:pub|priv)\s+)?const ([\w.]+)")
RAW = re.compile(r'(?<![\w"])r(#*)"')
CONTROL = re.compile(r"^(\}\s*)?(let\s+.*?=\s*|return\s+|[\w.\[\]]+\s*[-+*/|&]?=\s*)?(if|while|for|match|else|loop|try|provide)\b")


def skip_string(line, at):
    raw = at > 0 and line[at - 1] == "r" and (at < 2 or not (line[at - 2].isalnum() or line[at - 2] == "_"))
    at += 1
    while at < len(line):
        if line[at] == "\\" and not raw:
            at += 2
        elif line[at] == "$" and line[at : at + 2] == "${" and not raw:
            depth, at = 1, at + 2
            while at < len(line) and depth:
                if line[at] == '"':
                    at = skip_string(line, at)
                    continue
                depth += {"{": 1, "}": -1}.get(line[at], 0)
                at += 1
        elif line[at] == '"':
            return at + 1
        else:
            at += 1
    raise ValueError("a string stays open")


def scan(line):
    marks, stack, at = [], [], 0
    while at < len(line):
        c = line[at]
        if c == '"':
            at = skip_string(line, at)
            continue
        if c == "'":
            at += 4 if line[at + 1 : at + 2] == "\\" and line[at + 3 : at + 4] == "'" else 3
            if line[at - 1 : at] != "'":
                at = line.index("'", at) + 1
            continue
        if c in OPEN:
            stack.append((c, at))
        elif c in ")]}":
            if stack and OPEN[stack[-1][0]] == c:
                kind, start = stack.pop()
                marks.append((kind, start, at, len(stack)))
            else:
                marks.append((c, None, at, -1))
                stack = []
        elif not stack:
            marks.append((c, at, at, 0))
        at += 1
    for kind, start in stack:
        marks.append((kind, start, None, 0))
    return marks


def groups(line):
    return sorted((m for m in scan(line) if m[0] in OPEN and m[3] == 0 and m[1] is not None and m[2] is not None), key=lambda m: m[1])


def split(text, mark):
    parts, last = [], 0
    for kind, start, end, depth in sorted((m for m in scan(text) if m[1] is not None), key=lambda m: m[1]):
        if kind == mark and depth == 0 and start == end:
            parts.append(text[last:start].strip())
            last = start + 1
    parts.append(text[last:].strip())
    return [p for p in parts if p]


def angled(parts):
    out, open_angles = [], 0
    for part in parts:
        if open_angles > 0:
            out[-1] += ", " + part
        else:
            out.append(part)
        bare = re.sub(r'"[^"]*"|->|=>|<=|>=|\s[<>]\s|<<|>>(?=\s*\d)', "", part)
        open_angles += bare.count("<") - bare.count(">")
        open_angles = max(open_angles, 0) if re.search(r"\w<\w*[\w.<, ]*$", out[-1]) else 0
    return out


def role(line, group):
    kind, start, end, _ = group
    before, inside = line[:start].rstrip(), line[start + 1 : end].strip()
    if kind == "[" and re.search(r"[\w)\]]$", line[:start]):
        return "empty"
    if kind != "{":
        return "items" if inside else "empty"
    if not inside:
        return "empty"
    if re.search(r"\b(needs|fails)$", before) or (re.search(r"\bprovide$", before)) or re.search(r"\b(bundle|const) .*=$", before):
        return "list"
    if re.match(r"^(@.*\s)?((pub|priv)\s+)?(linear\s+)?struct\b", before):
        return "fields"
    if re.match(r"^(@.*\s)?((pub|priv)\s+)?enum\b", before):
        return "fields"
    if re.search(r"(^|[=(,{\s])match\s+(move\s+|mut\s+)?[^{]*$", before) and before.rfind("match ") > max(before.rfind("{"), before.rfind("=>")):
        return "arms"
    if re.search(r"\bcatch$", before):
        return "arms"
    head = re.match(r"^[\w\s,()\[\]]*=>", inside)
    if head and re.match(r"^(mut )?\w+(\s*,\s*(mut )?\w+)*\s*=>", inside):
        return "closure"
    if DECLARED.match(before) and "=" not in re.sub(r"\([^()]*\)", "", before):
        return "block"
    if re.search(r"(^|[^\w])(\.?[A-Z]\w*(<.*>)?|\w+(\.\w+)*\.[A-Z]\w*(<.*>)?)$", before) and re.match(r"^(\.\.|\w+\s*[:,]|\w+$)", inside):
        if not re.search(r"(^|\s)(if|while|for|match)\s[^{]*$", before):
            return "literal"
    return "block"


def inner(line, group, indent):
    kind, start, end, _ = group
    what, inside = role(line, group), line[start + 1 : end].strip()
    deep = indent + STEP
    if what == "closure":
        head, body = inside.split("=>", 1)
        return line[: start + 1] + " " + head.strip() + " =>", [deep + s for s in split(body.strip(), ";")]
    if what == "block":
        return line[: start + 1], [deep + s for s in split(inside, ";")]
    parts = angled(split(inside, ","))
    if what in ("fields", "literal", "arms"):
        return line[: start + 1], [deep + s for s in parts]
    if kind == "[" and len(parts) > 8 and max(map(len, parts)) < 30:
        rows, row = [], ""
        for part in parts:
            if row and len(deep) + len(row) + len(part) + 3 > MOST - 20:
                rows.append(deep + row)
                row = ""
            row += (" " if row else "") + part + ","
        return line[: start + 1], rows + [deep + row]
    if "; " in inside and kind == "[":
        return None
    if kind == "[" and re.search(r"\sfor\s", inside):
        return line[: start + 1], [deep + inside]
    if kind == "(" and len(parts) == 1 and re.search(r"(^|[^\w>.])$", line[:start]):
        return line[: start + 1], [deep + inside]
    return line[: start + 1], [deep + s + "," for s in parts]


def packed(line):
    for group in groups(line):
        what = role(line, group)
        inside = line[group[1] + 1 : group[2]]
        if what in ("block", "closure") and len(split(inside, ";")) > 1:
            return True
        if packed(inside.strip()):
            return True
    return False


def chained(line, indent):
    marks = sorted((m for m in scan(line) if m[1] is not None), key=lambda m: m[1])
    for sign in ("||", "&&"):
        cuts = [m[1] for m in marks if m[0] == sign[0] and m[3] == 0 and line[m[1] : m[1] + 2] == sign and line[m[1] - 1] == " "]
        if cuts:
            places = [0, *cuts, len(line)]
            rows = [line[a:b].rstrip() for a, b in zip(places, places[1:])]
            return [rows[0]] + [indent + STEP + r for r in rows[1:]]
    return None


def apart(line):
    indent = line[: len(line) - len(line.lstrip())]
    if len(line) <= MOST and not packed(line):
        return [line]
    whole = split(line.strip(), ";")
    if len(whole) > 1:
        return [r for w in whole for r in apart(indent + w)]
    found = [g for g in groups(line) if role(line, g) != "empty"]
    blocks = [g for g in found if role(line, g) in ("block", "closure", "arms")]
    if blocks and (CONTROL.match(line.strip()) or DECLARED.match(line.strip()) or packed(line) or blocks[-1][2] >= len(line.rstrip()) - 1):
        if not DECLARED.match(line.strip()) or role(line, blocks[-1]) != "block":
            chosen = blocks if CONTROL.match(line.strip()) else blocks[-1:]
        else:
            chosen = blocks[-1:]
        if packed(line) and len(line) <= MOST:
            chosen = [g for g in blocks if packed(line[: 0] + line[g[1] : g[2] + 1]) or len(split(line[g[1] + 1 : g[2]], ";")) > 1 or CONTROL.match(line.strip())] or chosen
    else:
        rest = [g for g in found if role(line, g) != "list"] or found
        if not rest:
            return chained(line, indent) or [line]
        big = max(rest, key=lambda g: g[2] - g[1])
        last = rest[-1]
        chosen = [last if last[2] - last[1] > 0.5 * (big[2] - big[1]) and last[1] < MOST else big]
        if chosen[0][2] - chosen[0][1] < 24:
            return chained(line, indent) or [line]
        broken = chained(line, indent)
        if broken and all(len(b) <= MOST for b in broken):
            return broken
    rows, tail = [], line
    for group in sorted(chosen, key=lambda g: -g[1]):
        made = inner(tail, group, indent)
        if made is None:
            return [line]
        head, body = made
        rows = body + [indent + tail[group[2] :].lstrip()] + rows
        tail = head
    rows = [tail] + rows
    if len(rows) == 1 or rows[0] == line:
        return [line]
    out = []
    for row in rows:
        out += apart(row) if row != line else [row]
    return out


def bare(text):
    return re.sub(r"[\s,;]", "", text)


def unused():
    called = subprocess.run(["git", "grep", "-hoE", r"\b[a-z_][a-z0-9_]{2,}\b", "--", "*.blood", "*.md"], capture_output=True, text=True, check=True)
    count = Counter(called.stdout.split())
    for path in files(["pkg"]):
        for name in re.findall(r"^(?:@.*\s)?pub fn ([\w.]+)", path.read_text(), re.M):
            if count[name.split(".")[-1]] <= 1:
                print(f"{path}: {name}")


def files(names):
    listed = subprocess.run(["git", "ls-files", "*.blood", *(["--", *names] if names else [])], capture_output=True, text=True, check=True).stdout.split()
    return [Path(f) for f in listed if f.endswith(".blood") and not GENERATED.search(f) and (not names or any(f == n or f.startswith(n.rstrip("/") + "/") for n in names))]


def main():
    if "--unused" in sys.argv:
        return unused()
    fix, names = "--fix" in sys.argv, [a for a in sys.argv[1:] if a != "--fix"]
    left = 0
    for path in files(names):
        text = path.read_text()
        out, block, closing = [], False, None
        for number, line in enumerate(text.split("\n"), 1):
            if closing:
                closing = None if closing in line else closing
                out.append(line)
                continue
            if (raw := RAW.search(line)) and f'"{raw[1]}' not in line[raw.end() :]:
                closing = f'"{raw[1]}'
                out.append(line)
                continue
            quotes = line.count('"""')
            if block or quotes:
                block = block != (quotes % 2 == 1)
                out.append(line)
                continue
            try:
                rows = apart(line)
            except (ValueError, IndexError, RecursionError):
                rows = [line]
            if bare("".join(rows)) != bare(line):
                rows = [line]
            if not fix and len(rows) > 1:
                left += 1
                print(f"{path}:{number}: {'too long' if len(line) > MOST else 'several statements on one line'}")
            if not fix and (name := CONSTANT.match(line)) and re.search(r"[a-z]", name[1].split(".")[-1]):
                left += 1
                print(f"{path}:{number}: {name[1]} is a constant and needs capitals")
            out += rows
        if fix and "\n".join(out) != text:
            path.write_text("\n".join(out))
    if left:
        print("run: just style --fix")
    sys.exit(1 if left else 0)


main()
