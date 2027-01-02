import json
import os
import re
import subprocess
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

import generated

ROOT = Path(__file__).resolve().parents[2]
CC = os.environ.get("BLOOD_CC", "clang")

KEYWORDS = set(
    """
    type fn let match loop use layer service from in is view move mut needs fails requires ensures provide test bundle break continue
    return if else for while pub priv trait impl struct enum const linear defer try catch fail namespace true false where extern self region as
    fork shareable assert union
    """.split()
)
PLAIN = {
    "void": "()",
    "char": "u8",
    "int": "i32",
    "unsigned int": "u32",
    "float": "f32",
    "double": "f64",
    "bool": "bool",
    "_Bool": "bool",
    "size_t": "u64",
    "uintptr_t": "u64",
    "uint8_t": "u8",
    "uint16_t": "u16",
    "uint32_t": "u32",
    "uint64_t": "u64",
    "int16_t": "i16",
    "int32_t": "i32",
    "int64_t": "i64",
    "Uint8": "u8",
    "Uint16": "u16",
    "Uint32": "u32",
    "Uint64": "u64",
    "Sint16": "i16",
    "Sint32": "i32",
    "Sint64": "i64",
}
NUMBERS = {"u8", "u16", "u32", "u64", "i16", "i32", "i64", "f32", "f64"}
LIMITS = {"UINT32_MAX": "0xFFFF_FFFF", "SIZE_MAX": "0xFFFF_FFFF_FFFF_FFFF", "UINT64_MAX": "0xFFFF_FFFF_FFFF_FFFF", "NAN": "std.f32.NAN"}
WIDENS = {
    "WGPUNativeSType": "WGPUSType",
    "WGPUNativeFeature": "WGPUFeatureName",
    "WGPUNativeAddressMode": "WGPUAddressMode",
}
RENAMES = {"BGPUInstance": "TlasInstance"}
MAY_BE_NULL = {("SDL_SetWindowFullscreenMode", "mode"), ("SDL_SetWindowShape", "shape")}
OPAQUE = {"SDL_Surface"}
CHAINED_ANSWERS = {"WGPUNativeLimits"}
OPTIONAL = ("wgpuBitey", "bgpu_native_")
OPTIONAL_HEADERS = ("atomic", "format", "mesh", "options", "rays", "spirv", "surface")


@dataclass
class Library:
    header: str
    types: tuple
    functions: tuple
    name: str
    beside: tuple = ()
    only: frozenset | None = None


LIBRARIES = [
    Library(
        "webgpu/wgpu_bitey.h",
        ("WGPU", "BGPU"),
        ("wgpu", "bgpu_native_"),
        "webgpu",
        beside=("wgpu.h", "webgpu.h", *(f"bgpu_{name}.h" for name in OPTIONAL_HEADERS)),
    ),
    Library("SDL3/SDL.h", ("SDL_",), ("SDL_",), "sdl", only=frozenset((ROOT / "tools/bindings/sdl.txt").read_text().split())),
]


@dataclass
class Header:
    prefixes: tuple
    text: str
    handles: set = field(default_factory=set)
    enums: dict = field(default_factory=dict)
    unnamed: dict = field(default_factory=dict)
    structs: dict = field(default_factory=dict)
    unions: set = field(default_factory=set)
    flags: dict = field(default_factory=dict)
    callbacks: dict = field(default_factory=dict)
    constants: dict = field(default_factory=dict)
    aliases: dict = field(default_factory=dict)
    functions: list = field(default_factory=list)

    def bare(self, name):
        if name in RENAMES:
            return RENAMES[name]
        prefix = next((one for one in self.prefixes if name.startswith(one)), "")
        return name[len(prefix) :].lstrip("_")

    def member(self, owner, constant):
        for one in (owner, *(more for more, base in WIDENS.items() if base == owner)):
            start = self.unnamed.get(one, one) + "_"
            if constant.startswith(start):
                return constant[len(start) :]
        return self.bare(constant)

    def calls_back(self, struct):
        return any("(*)" in self.callbacks.get(t, t) or self.calls_back(t) for _, t in self.structs.get(struct, []))


def snake(name):
    name = re.sub(r"(\d)D(?![a-z])", r"\1d", name)
    name = re.sub(r"([a-z])(\dd)(?![a-z])", r"\1_\2", name)
    name = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name)
    name = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1_\2", name).lower()
    return name + "_" if name in KEYWORDS else name


def untagged(spelled):
    return re.sub(r"^(const|struct|enum|union) ", "", spelled)


def clang(*args, source):
    return subprocess.run([CC, "-x", "c", *args, "-"], input=source, capture_output=True, text=True, check=True).stdout


def read_header(library):
    source = f"#include <{library.header}>\n"
    tree = clang("-std=c17", "-DWGPU_NULLABLE=_Nullable", "-fsyntax-only", "-Xclang", "-ast-dump=json", source=source)
    path = Path(re.search(rf'"(/[^"]*{re.escape(library.header)})"', clang("-E", source=source))[1])
    text = "".join(file.read_text() for file in (path, *(path.with_name(name) for name in library.beside)))
    header = Header(library.types, text)
    for node in json.loads(tree)["inner"]:
        name = node.get("name", "")
        if node["kind"] == "FunctionDecl" and name.startswith(library.functions):
            header.functions.append(node)
        elif not name and node["kind"] == "EnumDecl":
            read_unnamed(header, node)
        elif name.startswith(header.prefixes) and node["kind"] in READERS:
            READERS[node["kind"]](header, name, node)
    for constant, owner, value in re.findall(r"^#define (\w+) \(\((\w+)\)(\d+)\)", text, re.M):
        if owner in header.flags:
            header.flags[owner].append((constant, int(value)))
    for name in OPAQUE:
        header.structs.pop(name, None)
    widen(header)
    return header


def folded(node):
    if node["kind"] == "ConstantExpr" and "value" in node:
        return int(node["value"])
    return next((v for v in map(folded, node.get("inner", [])) if v is not None), None)


def read_enum(header, name, node):
    values, following = [], 0
    for one in node.get("inner", []):
        if one["kind"] == "EnumConstantDecl":
            written = folded(one)
            value = following if written is None else written
            following = value + 1
            values.append((one["name"], value))
    header.enums[name] = values


def read_unnamed(header, node):
    read_enum(header, "", node)
    values = header.enums.pop("")
    start = values[0][0].split("_")[0]
    if start.startswith(header.prefixes):
        header.enums[start + "Flags"] = values
        header.unnamed[start + "Flags"] = start


def read_record(header, name, node):
    fields = [(f["name"], f["type"]["qualType"]) for f in node.get("inner", []) if f["kind"] == "FieldDecl" and "name" in f]
    if node.get("tagUsed") == "union":
        header.unions.add(name)
    if fields and not any("unnamed" in spelled for _, spelled in fields):
        header.structs[name] = fields


def read_typedef(header, name, node):
    spelled = node["type"]["qualType"]
    pointer = re.match(r"struct (\w+) \*$", spelled)
    if pointer and pointer[1].endswith("Impl"):
        header.handles.add(name)
    elif "(*)" in spelled:
        header.callbacks[name] = spelled
    elif not re.match(r"(struct|enum|union) ", spelled):
        header.aliases[name] = spelled
        header.flags[name] = []


def read_constant(header, name, node):
    header.constants[name] = computed(header, node)
    owner = node["type"]["qualType"].replace("const ", "")
    header.flags.setdefault(owner, []).append((name, header.constants[name]))


def computed(header, node):
    if "value" in node and node["kind"] in ("IntegerLiteral", "ConstantExpr"):
        return int(node["value"])
    if node["kind"] == "BinaryOperator":
        left, right = (computed(header, side) for side in node["inner"])
        return {"|": left | right, "<<": left << right, "+": left + right}[node["opcode"]]
    if node["kind"] == "DeclRefExpr":
        return header.constants[node["referencedDecl"]["name"]]
    return next((v for v in (computed(header, part) for part in node.get("inner", [])) if v is not None), None)


READERS = {"EnumDecl": read_enum, "RecordDecl": read_record, "TypedefDecl": read_typedef, "VarDecl": read_constant}


def widen(header):
    for more, base in WIDENS.items():
        if more in header.enums:
            known = {header.member(base, name) for name, _ in header.enums[base]}
            header.enums[base] += [(name, value) for name, value in header.enums[more] if header.member(base, name) not in known]


class Writer:
    def __init__(self, library, header):
        self.library = library
        self.header = header
        self.opaque = set()
        self.constants = set()
        self.needed = []
        self.pointed = set()
        self.written_by_c = set(CHAINED_ANSWERS)
        self.done = set()
        self.body = []
        self.memory = []
        self.api = []
        self.extra = []
        self.initial = {}
        for name, fields in re.findall(r"_INIT _wgpu_MAKE_INIT_STRUCT\((\w+), \{(.*?)\n\}\)", header.text, re.S):
            self.initial[name] = dict(re.findall(r"/\*\.(\w+)=\*/(.*?) _wgpu_COMMA", fields))
        self.limits = {name: LIMITS[v] for name, v in re.findall(r"#define (WGPU_\w+) \((\w+)\)", header.text) if v in LIMITS}

    def is_listed(self, name):
        header = self.header
        return name in header.structs or name in header.enums or name in header.aliases or name in header.handles

    def is_address(self, blood):
        return blood.endswith(".At") or any(self.header.bare(h) == blood for h in self.header.handles | self.opaque)

    def type_of(self, spelled, place):
        spelled = spelled.replace("restrict", "").strip()
        nullable = "_Nullable" in spelled
        spelled = spelled.replace("_Nullable", "").strip()
        if self.library.name == "sdl" and spelled == "const char *" and place in ("param", "ret"):
            return "std.ffi.CStr" if place == "param" else "Option<std.ffi.CStr>"
        if array := re.match(r"(.*)\[(\d+)\]$", spelled):
            return f"[{self.type_of(array[1].strip(), 'elem')}; {array[2]}]"
        if pointer := re.match(r"(.*?)\s*(\*|\*const)$", spelled):
            return self.pointer_to(pointer[1].strip(), place)
        return self.value_of(untagged(untagged(spelled)), place, nullable)

    def pointer_to(self, spelled, place):
        inner = untagged(re.sub(r"\s*\bconst$", "", re.sub(r"^const ", "", spelled)))
        if inner in PLAIN or "*" in inner:
            return "u64"
        self.needed.append(inner)
        blood = self.header.bare(inner)
        if place == "elem" or self.is_listed(inner) or inner in self.header.unions:
            self.pointed.add(inner)
            blood += ".At"
        else:
            self.opaque.add(inner)
        return f"Option<{blood}>" if place in ("ret", "cbparam") else blood

    def value_of(self, name, place, nullable):
        if name == "WGPUBool":
            return "u32"
        if name == "WGPUStringView" and place == "cbparam":
            self.needed.append(name)
            return "move StringView"
        if name == "WGPUNativeDisplayHandle":
            return "[u64; 3]"
        if name in PLAIN:
            return "std.ffi.CSize" if name == "size_t" and place in ("param", "ret") else PLAIN[name]
        if name in self.header.callbacks or "(*)" in name:
            return self.callback(self.header.callbacks.get(name, name), place)
        self.needed.append(name)
        blood = self.header.bare(name)
        if name in self.header.handles:
            return f"Option<{blood}>" if place in ("ret", "cbparam") or (nullable and place == "param") else blood
        if not self.is_listed(name):
            self.opaque.add(name)
        return blood

    def callback(self, spelled, place):
        result, params = re.match(r"(.*?)\s*\(\*\)\((.*)\)$", spelled).groups()
        params = ", ".join(self.type_of(p.strip(), "cbparam") for p in params.split(",") if p.strip() != "void")
        result = self.type_of(result, "ret") if result != "void" else "()"
        blood = f"std.ffi.CFn<fn({params}) -> {result}>"
        return blood if place == "field" else f"Option<{blood}>"

    def default(self, struct, name, blood):
        header = self.header
        if blood.startswith("Option<"):
            return ".None"
        if foreign := re.match(r"std\.ffi\.(\w+)(<.*>)$", blood):
            return f"std.ffi.{foreign[1]}.null{foreign[2]}()"
        if self.is_address(blood):
            return f"{blood} {{ raw: 0 }}"
        if blood.startswith("["):
            count = int(blood.split(";")[1].strip(" ]"))
            return f"[{', '.join(['0.0' if blood[1] == 'f' else '0'] * count)}]"
        if blood == "bool":
            return "false"
        written = self.initial.get(struct, {}).get(name)
        if written in self.limits:
            return self.limits[written]
        if blood in NUMBERS:
            return number(written, is_float=blood[0] == "f")
        if written is None:
            is_struct = any(header.bare(s) == blood for s in header.structs)
            return f"{blood} {{}}" if is_struct else f"{blood} {{ bits: 0 }}"
        if not written.startswith("_wgpu_ENUM_ZERO") and (written.startswith("_wgpu_STRUCT_ZERO") or written.endswith("_INIT")):
            return f"{blood} {{}}"
        if any(name == written for values in (*header.enums.values(), *header.flags.values()) for name, _ in values):
            self.constants.add(written)
            return f"{blood} {{ bits: @VAL_{written}@ }}"
        return f"{blood} {{ bits: 0 }}"

    def functions(self):
        seen = set()
        for node in self.header.functions:
            name, spelled = node["name"], node["type"]["qualType"]
            if name in seen or (self.library.only and name not in self.library.only):
                continue
            seen.add(name)
            if "va_list" in spelled or "..." in spelled:
                continue
            params = ", ".join(self.params(name, node))
            result = spelled.split("(")[0].strip()
            if result.endswith("*"):
                self.written_by_c.add(re.sub(r"^(const|struct) ", "", result[:-1].strip()))
            result = "" if result == "void" else " -> " + self.type_of(result, "ret")
            prefix = next((one for one in (*OPTIONAL, *self.library.functions) if name.startswith(one)))
            if prefix in OPTIONAL:
                self.extra.append((snake(name[len(prefix) :]), params, result, name))
            else:
                self.api.append(f'    pub fn {snake(name[len(prefix) :])}({params}){result} = "{name}"')

    def params(self, function, node):
        given = [(p["name"], p["type"]["qualType"]) for p in node.get("inner", []) if p["kind"] == "ParmVarDecl" and "name" in p]
        written = []
        k = 0
        while k < len(given):
            name, spelled = given[k]
            if spelled == "const void *" and k + 1 < len(given) and given[k + 1][1] == "size_t":
                written.append(f"{snake(name)}: [u8]")
                k += 2
                continue
            written.append(self.param(function, given[k - 1] if k > 0 else ("", ""), name, spelled))
            k += 1
        return written

    def param(self, function, before, name, spelled):
        header, blood = self.header, snake(name)
        listed = re.match(r"const (\w+) \*$", spelled)
        if listed and before[1] in ("size_t", "uint32_t") and before[0].endswith("ount"):
            return f"@ptr {blood}: [{self.type_of(listed[1], 'elem')}]"
        may_be_null = (function, name) in MAY_BE_NULL
        if pointer := re.match(r"(const )?(?:struct )?(\w+) \*( _Nullable)?$", spelled):
            is_read, target, nullable = pointer[1], pointer[2], pointer[3]
            how = "" if is_read else "mut "
            if (target in header.structs or target in header.unions) and target not in self.opaque:
                self.needed.append(target)
                if not is_read:
                    self.written_by_c.add(target)
                if is_read or not header.calls_back(target):
                    bare = header.bare(target)
                    return f"{how}{blood}: {f'Option<{bare}>' if nullable or may_be_null else bare}"
            elif target not in ("void", "char") and (target in PLAIN or (self.is_listed(target) and target not in header.structs)):
                if not is_read:
                    self.written_by_c.add(target)
                many = "[u64]" if target in header.handles and not is_read else f"[{self.type_of(target, 'elem')}]"
                return f"@ptr {how}{blood}: {f'Option<{many}>' if nullable else many}"
        written = self.type_of(spelled, "param")
        if may_be_null:
            written = f"Option<{written}>"
        return f"{'move ' if re.sub(r'^(const|struct) ', '', spelled) in header.structs else ''}{blood}: {written}"

    def reach_fields(self):
        left = list(self.written_by_c)
        while left:
            for _, spelled in self.header.structs.get(left.pop(), []):
                name = re.sub(r"\b(const|struct|enum|union)\b|[*]", "", spelled).strip()
                if self.is_listed(name) and name not in self.written_by_c:
                    self.written_by_c.add(name)
                    left.append(name)

    def declare_needed(self):
        while self.needed:
            self.declare(self.needed.pop())

    def declare(self, name):
        if name in self.done:
            return
        self.done.add(name)
        header = self.header
        if name in header.handles or name in self.opaque:
            self.declare_handle(name)
        elif name in header.enums or (name in header.aliases and name not in header.callbacks):
            self.declare_enum(name)
        elif name in header.unions:
            self.declare_union(name)
        elif name in header.structs:
            self.declare_struct(name)

    def declare_handle(self, name):
        blood = self.header.bare(name)
        self.body.append(f"""@derive(Copy, Eq)
@repr(transparent)
pub struct {blood} {{ priv raw: u64 }}
pub fn {blood}.null() -> {blood} {{ {blood} {{ raw: 0 }} }}
pub fn {blood}.is_null(h: {blood}) -> bool {{ h.raw == 0 }}
""")
        if name in self.written_by_c and name in self.header.handles:
            self.body[-1] += f"pub fn {blood}.from_raw(raw: u64) -> {blood} {{ {blood} {{ raw }} }}\n"

    def declare_enum(self, name):
        header, blood = self.header, self.header.bare(name)
        if name in header.enums:
            base = "i32" if any(value < 0 for _, value in header.enums[name]) else "u32"
        else:
            base = PLAIN.get(header.aliases[name]) or ("u64" if header.aliases[name] == "WGPUFlags" else "u32")
        self.body.append(f"@derive(Copy, Eq, Show)\n@repr(transparent)\npub struct {blood} {{ pub bits: {base} }}")
        for constant, _ in header.enums.get(name) or header.flags.get(name) or []:
            if not constant.endswith("_Force32"):
                short = header.member(name, constant)
                short = "_" + short if short[0].isdigit() else short
                self.body.append(f"pub const {blood}.{short}: {blood} = {blood} {{ bits: @VAL_{constant}@ }}")
                self.constants.add(constant)
        self.body.append("")

    def declare_union(self, name):
        blood = self.header.bare(name)
        lower = snake(blood)
        self.body.append(f"@derive(Copy)\n@repr(C)\npub struct {blood} {{ pub words: [u64; @WORDS_{name}@] = [0; @WORDS_{name}@] }}")
        for part, spelled in self.header.structs[name]:
            if PLAIN.get(spelled) == "u32":
                self.body.append(f"pub fn {blood}.{snake(part)}(e: {blood}) -> u32 {{ (e.words[0] & 0xFFFF_FFFF).to_u32() }}")
            if spelled in PLAIN or spelled not in self.header.structs:
                continue
            self.needed.append(spelled)
            view = self.header.bare(spelled)
            into, back = f"{lower}_to_{snake(view)}", f"{snake(view)}_to_{lower}"
            size = f"std.ffi.CSize.from_u64(std.mem.size_of<{view}>())"
            self.memory += [
                f'    priv fn {into}(mut to: {view}, from: {blood}, size: std.ffi.CSize) -> u64 = "memmove"',
                f'    priv fn {back}(mut to: {blood}, from: {view}, size: std.ffi.CSize) -> u64 = "memmove"',
            ]
            self.body += [
                f"pub fn {blood}.{snake(part)}(e: {blood}) -> {view} needs {{ Memory }} "
                f"{{ let to = {view} {{}}; let _ = Memory.{into}(mut to, e, {size}); to }}",
                f"pub fn {blood}.of_{snake(part)}(v: {view}) -> {blood} needs {{ Memory }} "
                f"{{ let to = {blood} {{}}; let _ = Memory.{back}(mut to, v, {size}); to }}",
            ]
        self.body.append("")

    def declare_struct(self, name):
        blood = self.header.bare(name)
        fields, readers = [], []
        for part, spelled in self.header.structs[name]:
            kind = self.type_of(spelled, "field")
            if name in self.written_by_c and self.is_address(kind):
                readers.append(f"pub fn {blood}.{snake(part)}_of(v: {blood}) -> {kind} {{ {kind} {{ raw: v.{snake(part)} }} }}\n")
                kind = "u64"
            fields.append(f"    pub {snake(part)}: {kind} = {self.default(name, part, kind)}\n")
        self.body.append(f"@derive(Copy)\n@repr(C)\npub struct {blood} {{\n{''.join(fields)}}}\n{''.join(readers)}")

    def cross(self, name):
        header, blood = self.header, self.header.bare(name)
        if name not in header.structs and name not in self.pointed:
            return
        lower, size = snake(blood), f"std.mem.size_of<{blood}>()"
        self.memory.append(f'    priv fn put_{lower}(to: u64, @ptr from: [{blood}], size: std.ffi.CSize) -> u64 = "memmove"')
        self.body.append(f"""@derive(Copy, Eq)
@repr(transparent)
pub struct {blood}.At {{ priv raw: u64 }}
pub fn {blood}.At.null() -> {blood}.At {{ {blood}.At {{ raw: 0 }} }}
pub fn {blood}.At.is_null(p: {blood}.At) -> bool {{ p.raw == 0 }}
pub fn {blood}.At.address(p: {blood}.At) -> u64 {{ p.raw }}
pub fn {blood}.put_all(xs: [{blood}], mut s: bitey.host.c.Scratch) -> {blood}.At needs {{ Memory }} {{
    let size = xs.len() * {size}
    let raw = s.take(size)
    let _ = Memory.put_{lower}(raw, xs, std.ffi.CSize.from_u64(size))
    {blood}.At {{ raw }}
}}
pub fn {blood}.put(x: {blood}, mut s: bitey.host.c.Scratch) -> {blood}.At needs {{ Memory }} {{ {blood}.put_all([x], mut s) }}""")
        if name in header.structs and header.structs[name][0][0] == "chain" and name != "WGPUChainedStruct":
            self.body.append(f"pub fn {blood}.At.chain(p: {blood}.At) -> ChainedStruct.At {{ ChainedStruct.At {{ raw: p.raw }} }}")
        if name in self.written_by_c and name not in header.handles and not header.calls_back(name):
            empty = f"{blood} {{}}" if name in header.structs else f"{blood} {{ bits: 0 }}"
            self.memory.append(f'    priv fn get_{lower}(@ptr mut to: [{blood}], from: u64, size: std.ffi.CSize) -> u64 = "memmove"')
            self.body += [
                f"pub fn {blood}.At.read_all(p: {blood}.At, mut to: [{blood}]) needs {{ Memory }} "
                f"{{ let _ = Memory.get_{lower}(mut to, p.raw, std.ffi.CSize.from_u64(to.len() * {size})) }}",
                f"pub fn {blood}.At.from_address(raw: u64) -> {blood}.At {{ {blood}.At {{ raw }} }}",
                f"pub fn {blood}.At.read(p: {blood}.At) -> {blood} needs {{ Memory }} {{ let to = [{empty}]; p.read_all(mut to); to[0] }}",
            ]
        self.body.append("")

    def extension(self):
        if not self.extra:
            return []
        plain = [(name, params.replace("@ptr ", ""), result) for name, params, result, _ in self.extra]
        operations = [f"    fn {name}({params}){result}" for name, params, result in plain]
        calls = [f"{o} {{ Extra.{name}({passed(params)}) }}" for o, (name, params, _) in zip(operations, plain, strict=True)]
        blanks = [f"{o} {blank(result)}" for o, (_, _, result) in zip(operations, plain, strict=True)]
        return [
            "",
            "pub shareable extern service Extra {",
            *(f'    pub fn {name}({params}){result} = "{symbol}"' for name, params, result, symbol in self.extra),
            "}",
            "",
            "pub shareable service Extension {",
            "    fn found() -> bool",
            *operations,
            "}",
            "",
            "pub layer Extension.Full: Extension needs { Extra } {",
            "    fn found() -> bool { true }",
            *calls,
            "}",
            "",
            "pub layer Extension.Stock: Extension {",
            "    fn found() -> bool { false }",
            *blanks,
            "}",
        ]

    def layouts(self):
        structs = sorted(name for name in self.done if name in self.header.structs)
        sizes = []
        for name in structs:
            blood = self.header.bare(name)
            sizes.append(f"    assert std.mem.size_of<{blood}>() == @SIZE_{name}@ && std.mem.align_of<{blood}>() == @ALIGN_{name}@")
        return structs, ["", 'test "layouts match the C header" {', *sizes, "}"]

    def text(self):
        self.functions()
        self.needed += self.header.unnamed
        self.reach_fields()
        self.declare_needed()
        if self.library.only is None:
            for name in self.header.structs:
                self.declare(name)
        self.declare_needed()
        for name in sorted(self.done):
            self.cross(name)
        structs, test = self.layouts()
        lines = [
            f"namespace bitey.host.{self.library.name}",
            "",
            *self.body,
            "pub shareable extern service Memory {",
            *self.memory,
            "}",
            "",
            "pub shareable extern service Api {",
            *self.api,
            "}",
            *self.extension(),
            *test,
        ]
        return measured(self.library, structs, sorted(self.constants), "\n".join(lines) + "\n")


def number(written, is_float):
    if written is None:
        return "0.0" if is_float else "0"
    written = {"WGPU_TRUE": "1", "WGPU_FALSE": "0"}.get(written, written)
    if is_float:
        written = written.rstrip("f").rstrip(".")
        written += "" if "." in written else ".0"
    return written if re.match(r"-?(0x[\dA-Fa-f]+|[\d.]+)$", written) else "0"


def passed(params):
    names = []
    for param in re.split(r", (?=(?:mut |move )?\w+: )", params):
        if param:
            name = param.split(":")[0]
            how = next((h for h in ("mut ", "move ") if name.startswith(h)), "")
            names.append(how + name.split()[-1])
    return ", ".join(names)


def blank(result):
    if not result:
        return "{}"
    if "Option<" in result:
        return "{ .None }"
    name = result.removeprefix(" -> ")
    if name == "Future":
        return "{ Future {} }"
    return "{ 0 }" if name in ("u32", "u64") else f"{{ {name} {{ bits: 0 }} }}"


def measured(library, structs, constants, text):
    lines = [f"#include <stdio.h>\n#include <{library.header}>\nint main(void) {{"]
    lines += [f'printf("SIZE_{s} %zu\\nALIGN_{s} %zu\\nWORDS_{s} %zu\\n", sizeof({s}), _Alignof({s}), sizeof({s}) / 8);' for s in structs]
    lines += [f'printf("VAL_{c} %lld\\n", (long long)({c}));' for c in constants]
    with tempfile.TemporaryDirectory() as work:
        clang("-Wno-everything", "-o", f"{work}/measure", source="\n".join([*lines, "}"]) + "\n")
        found = subprocess.run([f"{work}/measure"], capture_output=True, text=True, check=True).stdout
    values = dict(line.split() for line in found.splitlines())
    return re.sub(r"@((?:SIZE|ALIGN|WORDS|VAL)_\w+)@", lambda m: values[m[1]], text)


def main():
    files = {}
    for library in LIBRARIES:
        files[ROOT / f"pkg/host/{library.name}/api.blood"] = Writer(library, read_header(library)).text()
    generated.write_or_check("bindings", files)


if __name__ == "__main__":
    main()
