import os, re, shutil, subprocess, sys

LIST = 'tools/ship/parts.txt'
SHADERS = 'pkg/render/shaders/shaders.blood'
MODULE = re.compile(r'^    modules\.insert\("([^"]+)", r#"(.*?)"#\)$', re.M | re.S)
MENTION = re.compile(r'bitey(?:::[a-z_0-9]+)+')
SKIPPED = {'.git', '.blood', '.direnv', 'build', 'wip', 'node_modules'}


def read(path):
    with open(path, encoding='utf-8') as file:
        return file.read()


def write(path, text):
    with open(path, 'w', encoding='utf-8') as file:
        file.write(text)


def files_in(root, *endings):
    for folder, folders, names in os.walk(root):
        folders[:] = sorted(f for f in folders if f not in SKIPPED)
        for name in sorted(names):
            if name.endswith(endings):
                yield os.path.join(folder, name)


def closing(text, at):
    pairs = {'(': ')', '{': '}', '[': ']'}
    opened, closed, depth = text[at], pairs[text[at]], 0
    for i in range(at, len(text)):
        if text[i] == opened:
            depth += 1
        elif text[i] == closed:
            depth -= 1
            if depth == 0:
                return i
    return -1


def body_of(text, start):
    at = closing(text, text.index('(', start)) + 1
    while True:
        at = text.index('{', at)
        before = re.search(r'(\w+)\s*$', text[:at])
        if before and before[1] in ('needs', 'fails'):
            at = closing(text, at) + 1
            continue
        line = text.find('\n', at)
        line = len(text) if line < 0 else line
        if text[at:line].strip() == '{':
            return at, text.index('\n}', at) + 2
        return at, line


class Engine:
    def __init__(self, root):
        self.root = root
        if not os.path.exists(os.path.join(root, LIST)):
            sys.exit(f'this commit of the engine has no {LIST}, so nothing can be left out of it')
        self.parts = {}
        for line in read(os.path.join(root, LIST)).splitlines():
            if line.strip():
                name, kind, rest = line.split(' ', 2)
                self.parts.setdefault(name, []).append((kind, rest))
        self.texts = {p: read(p) for p in files_in(os.path.join(root, 'pkg'), '.blood')}

    def functions(self, pattern):
        found = []
        shape = re.compile(r'^(?:pub |priv )?fn (' + pattern + r')\(', re.M)
        for path, text in self.texts.items():
            for hit in shape.finditer(text):
                found.append((path, hit[1]))
        return found

    def doors(self, part):
        found, folders = [], []
        for kind, rest in self.parts[part]:
            if kind == 'shaders':
                folders.append(rest)
            elif kind == 'fn':
                name, body = rest.split(' ', 1)
                hits = self.functions(re.escape(name))
                if len(hits) != 1:
                    sys.exit(f'{LIST}: {part} names `{name}`, and the engine has {len(hits)} functions of that name')
                found.append((*hits[0], body))
            elif kind == 'pass':
                hits = self.functions(re.escape(rest) + r'\.(?:new|prepare|(?:fetch|record)\w*)')
                if f'{rest}.prepare' not in [name for _, name in hits]:
                    sys.exit(f'{LIST}: {part} names `{rest}`, which has no `prepare`')
                for path, name in hits:
                    found.append((path, name, f'{rest} {{}}' if name.endswith('.new') else ''))
            else:
                sys.exit(f'{LIST}: `{kind}` is not `pass`, `fn`, or `shaders`')
        return found, folders

    def leave_out(self, parts, game):
        gone = set()
        for part in parts:
            found, folders = self.doors(part)
            for path, name, body in found:
                text = self.texts[path]
                start = re.search(r'^(?:pub |priv )?fn ' + re.escape(name) + r'\(', text, re.M).start()
                first, last = body_of(text, start)
                self.texts[path] = text[:first] + ('{ ' + body + ' }' if body else '{}') + text[last:]
                if body.startswith(name.split('.')[0] + ' ') or not body:
                    gone.add(path)
                write(path, self.texts[path])
            for folder in folders:
                gone.update(p for p in self.texts if p.startswith(os.path.join(self.root, folder)))
        self.drop_shaders(gone, game)

    def drop_shaders(self, gone, game):
        place = os.path.join(self.root, SHADERS)
        text = self.texts[place]
        modules = {hit[1]: set(MENTION.findall(hit[2])) - {hit[1]} for hit in MODULE.finditer(text)}
        dropped, kept = set(), set()
        for path, body in self.texts.items():
            if path != place:
                (dropped if path in gone else kept).update(MENTION.findall(body))
        for path in files_in(game, '.blood', '.wgsl'):
            kept.update(MENTION.findall(read(path)))
        needed = self.reached(modules, kept | (set(modules) - self.reached(modules, dropped)))
        blank = set(modules) - needed
        write(place, MODULE.sub(lambda hit: f'    modules.insert("{hit[1]}", "")' if hit[1] in blank else hit[0], text))

    def reached(self, modules, names):
        found, left = set(), list(names)
        while left:
            name = left.pop()
            if name in modules and name not in found:
                found.add(name)
                left.extend(modules[name])
        return found


def git(folder, *args):
    subprocess.run(['git', '-C', folder, *args], check=True, stdout=sys.stderr)


def commit_in(lock):
    for entry in lock.split('LockedDep {')[1:]:
        if re.search(r'^\s*name: "bitey"$', entry, re.M):
            found = re.search(r'^\s*commit: "([0-9a-f]{40})"$', entry, re.M)
            if found:
                return found[1]
    sys.exit('package.lock pins no commit of the engine; run `blood pkg lock` first')


def copy(source, target, work):
    def unwanted(folder, names):
        return [n for n in names if n in SKIPPED or n == 'result' or os.path.abspath(os.path.join(folder, n)) == work]

    shutil.copytree(source, target, ignore=unwanted)


def wanted_in(path, engine):
    names = []
    for line in read(path).splitlines():
        name = line.strip()
        if name and name not in names:
            if name not in engine.parts:
                sys.exit(f'{path}: no part is called `{name}`; there are ' + ', '.join(engine.parts))
            names.append(name)
    return names


def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--check':
        engine = Engine(sys.argv[2])
        for part in engine.parts:
            engine.doors(part)
        return
    if len(sys.argv) != 4:
        sys.exit('usage: without.py NAME FOLDER WORK, or without.py --check ENGINE')
    name, source, work = sys.argv[1], sys.argv[2], os.path.abspath(sys.argv[3])
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    target = os.path.join(work, 'engine')
    manifest = read(os.path.join(source, 'package.blood'))
    address = re.search(r'Dep \{\s*name: "bitey",?\s*source: \.Git \{ url: "([^"]+)", branch: "([^"]+)"', manifest)
    if address:
        commit = commit_in(read(os.path.join(source, 'package.lock')))
        subprocess.run(['git', 'clone', '-q', '--no-checkout', address[1], target], check=True, stdout=sys.stderr)
        git(target, 'checkout', '-q', '-B', address[2], commit)
        game = os.path.join(work, 'game')
        copy(source, game, work)
    else:
        copy('.', target, work)
        game = os.path.join(target, os.path.relpath(source, '.'))
    engine = Engine(target)
    parts = wanted_in(os.path.join(source, 'without.txt'), engine)
    engine.leave_out(parts, game)
    print(f'{name} is built without ' + ', '.join(parts), file=sys.stderr)
    if address:
        git(target, 'add', '-A', 'pkg')
        git(target, '-c', 'user.name=without', '-c', 'user.email=without@localhost', '-c', 'commit.gpgsign=false', 'commit', '-q', '--allow-empty', '-m', 'without')
        for path in files_in(game, 'package.blood'):
            write(path, read(path).replace(address[1], 'file://' + target))
        os.remove(os.path.join(game, 'package.lock'))
    print(game if address else target)


main()
