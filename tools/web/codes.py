import sys

import generated

ROOT = generated.ROOT


def rows():
    groups = {}
    for line in (ROOT / "tools/web/codes.txt").read_text().splitlines():
        group, name, number = line.split()
        known = groups.setdefault(group, {})
        if name in known or int(number) in known.values():
            sys.exit(f"tools/web/codes.txt gives {group} {name} {number} twice")
        known[name] = int(number)
    return groups


def camel(name):
    first, *rest = name.split("_")
    return first + "".join(word.capitalize() for word in rest)


def blood(groups):
    blocks = []
    for group, codes in groups.items():
        kind = "i32" if min(codes.values()) < 0 else "u32"
        blocks.append("\n".join(f"priv const {group}_{name.upper()}: {kind} = {number}" for name, number in codes.items()))
    return "namespace bitey.web\n\n" + "\n\n".join(blocks) + "\n"


def script(groups):
    blocks = []
    for group, codes in groups.items():
        lines = "\n".join(f"  {camel(name)}: {number}," for name, number in codes.items())
        blocks.append(f"export const {group} = {{\n{lines}\n}};")
    return "\n\n".join(blocks) + "\n"


groups = rows()
generated.write_or_check("web", {ROOT / "pkg/web/codes.blood": blood(groups), ROOT / "pkg/web/js/codes.js": script(groups)})
