import re
import sys
from pathlib import Path

ENGINE = Path(__file__).resolve().parents[2] / "pkg"
SKIPPED = {".blood", ".git", ".direnv", "build", "wip"}
WORD = re.compile(r"(?<![\w.])[a-z_]\w*(?:\.[A-Za-z_]\w*)+")
SERVICE = re.compile(r"\bstd\.sys\.(Clock|Db|Env|Fs|Net|Process|Random|Scheduler|Stdio|Tty)\b")
THREADS = re.compile(r"\bfork\b")
GRANTS = re.compile(r"^    grants: \[", re.M)
BLOCK = re.compile(r"^    deps: \[\n.*?^    \]\n", re.M | re.S)


def closing(text, at, pair="{}"):
    depth = 0
    for k in range(at, len(text)):
        depth += (text[k] == pair[0]) - (text[k] == pair[1])
        if depth == 0:
            return k
    sys.exit("a list or a Dep in a manifest has no end")


def deps_in(manifest):
    found = {}
    for start in re.finditer(r"\bDep \{", manifest):
        entry = manifest[start.start() : closing(manifest, start.end() - 1) + 1]
        found[re.search(r'\bname: "([^"]+)"', entry)[1]] = entry
    return found


def engine():
    packages = {}
    for path in sorted(ENGINE.glob("*/package.blood")):
        manifest = path.read_text()
        name = re.search(r'^    name: "([^"]+)"', manifest, re.M)[1]
        packages[name] = (path.parent, deps_in(manifest), re.search(r"^    ffi:", manifest, re.M) is not None, "allow_ffi: true" in manifest)
    return packages


def own_caps(folder, deps):
    found = set()
    for file in folder.rglob("*.blood"):
        if file.name == "package.blood" or file.name.endswith("_tests.blood") or SKIPPED & set(file.relative_to(folder).parts):
            continue
        text = file.read_text()
        found.update(SERVICE.findall(text))
        if THREADS.search(text):
            found.add("Scheduler")
    for name, dep in deps.items():
        if not name.startswith("bitey"):
            listed = re.search(r"\bcaps: \[([^\]]*)\]", dep)
            found.update(re.findall(r"\w+", listed[1]) if listed else [])
    return found


def caps_of(packages):
    own = {name: own_caps(folder, deps) for name, (folder, deps, _, _) in packages.items()}
    return {name: sorted(set().union(*(own[each] for each in reached([name], packages)))) for name in packages}


def callbacks():
    names = {name for file in ENGINE.glob("host/**/*.blood") for name in re.findall(r'@c_fn\("(bitey_\w+)"\)', file.read_text())}
    return ", ".join(f'"{name}"' for name in sorted(names))


def named_in(folder, known):
    found = set()
    for file in sorted(folder.rglob("*.blood")):
        if file.name == "package.blood" or SKIPPED & set(file.relative_to(folder).parts):
            continue
        for word in WORD.findall(re.sub(r"^namespace .*", "", file.read_text(), flags=re.M)):
            while word and word not in known:
                word = word.rpartition(".")[0]
            found.add(word)
    return found - {""}


def reached(names, packages):
    found, left = set(), list(names)
    while left:
        name = left.pop()
        if name in packages and name not in found:
            found.add(name)
            left += packages[name][1]
    return found


def entry(name, address, packages, caps):
    folder, _, has_ffi, passes_ffi = packages[name]
    parts = [f'name: "{name}"']
    if address:
        parts.append(f"source: .Git {{ {address}, path: \"pkg/{folder.name}\" }}")
    parts.append(f"caps: [{', '.join('.' + cap for cap in caps[name])}]")
    if has_ffi or address and passes_ffi:
        parts.append("allow_ffi: true")
    if address and name == "bitey.host":
        parts.append(f"allow_callbacks: [{callbacks()}]")
        return "        Dep {\n" + "".join(f"            {part}\n" for part in parts) + "        }\n"
    return f"        Dep {{ {', '.join(parts)} }}\n"


def ordered(old):
    return re.sub(r"(allow_ffi: true), (caps: \[[^\]]*\])", r"\2, \1", old)


def written(folder, manifest, packages, caps):
    listed = deps_in(BLOCK.search(manifest)[0])
    others = {name for name in listed if name not in packages}
    own = re.search(r'^    name: "([^"]+)"', manifest, re.M)[1]
    named = named_in(folder, set(packages) | others) - {own}
    address = re.search(r'\bname: "bitey"\n?,?\s*source: \.Git \{ (url: "[^"]+", (?:branch|tag|rev): "[^"]+")', manifest)
    wanted = reached(named, packages)
    if not address:
        wanted = {name for name in wanted if name in named or packages[name][2]}
    lines = [entry(name, address and address[1], packages, caps) for name in sorted(wanted)]
    lines += [f"        {ordered(listed[name])}\n" for name in sorted(others) if name in named or "source:" in listed[name]]
    return BLOCK.sub(lambda _: f"    deps: [\n{''.join(lines)}    ]\n", manifest, count=1)


def source_of(dep):
    parts = [found[0] for name in ("url", "path") if (found := re.search(rf'\b{name}: "[^"]+"', dep))]
    return f".Git {{ {', '.join(parts)} }}" if parts else ".Blood"


def approvals(manifest, packages):
    listed = deps_in(BLOCK.search(manifest)[0])
    lines = []
    for name in sorted(set(listed) & set(packages)):
        if "source:" not in listed[name]:
            continue
        for inner, dep in sorted(packages[name][1].items()):
            caps = re.search(r"\bcaps: \[([^\]]+)\]", dep)
            if inner not in packages and caps:
                lines.append(f'        Grant {{ source: {source_of(dep)}, via: ["{name}", "{inner}"], caps: [{caps[1]}] }}\n')
    return lines


def approved(workspace, lines):
    missing = "".join(line for line in lines if line.strip() not in workspace)
    if not missing:
        return workspace
    if found := GRANTS.search(workspace):
        end = closing(workspace, found.end() - 1, "[]")
        listed = workspace[found.end() : end].strip()
        if listed:
            missing += f"        {listed.rstrip(',')}\n"
        return f"{workspace[: found.end()]}\n{missing}    {workspace[end:]}"
    return re.sub(r"\}\s*\Z", lambda _: f"    grants: [\n{missing}    ]\n}}\n", workspace)


def main():
    asked = sys.argv[1:]
    is_check = "--check" in asked
    folders = [Path(name) for name in asked if name != "--check"]
    if not folders:
        sys.exit("usage: deps [--check] FOLDER...\nwrites the packages that the code of a game names into its package.blood")
    packages = engine()
    caps = caps_of(packages)
    stale = False
    for folder in folders:
        path = folder / "package.blood"
        if not path.exists():
            sys.exit(f"{path} is missing")
        manifest = path.read_text()
        if not BLOCK.search(manifest):
            sys.exit(f"{path} has no list of deps")
        made = written(folder, manifest, packages, caps)
        changes = [(path, manifest, made)]
        workspace = folder / "workspace.blood"
        if workspace.exists():
            text = workspace.read_text()
            changes.append((workspace, text, approved(text, approvals(made, packages))))
        for file, old, new in changes:
            if new == old:
                continue
            if is_check:
                print(f"{file} doesn't list what the code names; run: tools/game/deps {folder}", file=sys.stderr)
                stale = True
            else:
                file.write_text(new)
                print(f"wrote {file}")
    sys.exit(stale)


main()
