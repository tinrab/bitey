import pathlib
from dataclasses import dataclass

import generated

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = ROOT / "tools/vectors"
OUT = ROOT / "pkg/bitey/math"
WIDTH = 140
AXES = "xyzw"


@dataclass
class Kind:
    scalar: str
    prefix: str
    group: str
    wide: str = ""
    long: str = ""
    whole: str = ""
    listed: bool = False

    def vec(self, n):
        return f"{self.prefix}Vec{n}"

    @property
    def signed(self):
        return not self.scalar.startswith("u")


KINDS = [
    Kind("f32", "", "float", listed=True),
    Kind("f64", "D", "float"),
    Kind("i8", "I8", "whole", wide="i32", long="i64", whole="I"),
    Kind("i16", "I16", "whole", wide="i32", long="i64", whole="I"),
    Kind("i32", "I", "whole", wide="i32", long="i64", listed=True),
    Kind("i64", "I64", "whole", wide="i64", long="i64"),
    Kind("u8", "U8", "whole", wide="u32", long="u64", whole="U"),
    Kind("u16", "U16", "whole", wide="u32", long="u64", whole="U"),
    Kind("u32", "U", "whole", wide="u32", long="u64", listed=True),
    Kind("u64", "U64", "whole", wide="u64", long="u64"),
]
COMPARISONS = {"less": "<", "at_most": "<=", "more": ">", "at_least": ">=", "same": "=="}
WAYS = {"UP": "y+", "DOWN": "y-", "RIGHT": "x+", "LEFT": "x-", "BACK": "z+", "FORWARD": "z-"}


def cast(value, source, target):
    return value if source == target else f"{value}.to_{target}()"


class File:
    def __init__(self):
        self.lines = ["namespace bitey", ""]

    def text(self):
        return "\n".join(self.lines).rstrip("\n") + "\n"

    def struct(self, name, scalar, axes, start, listed, hashed):
        derives = ["Copy"] + ["bitey.Fields"] * listed + ["std.Eq"] + ["std.Hash"] * hashed + ["Default", "std.Json", "std.Show"]
        fields = ", ".join(f"pub {a}: {scalar} = {start}" for a in axes)
        self.lines += [f"@derive({', '.join(derives)})", f"pub struct {name} {{ {fields} }}", ""]

    def constant(self, owner, name, values):
        fields = ", ".join(f"{a}: {v}" for a, v in zip(AXES, values))
        self.lines.append(f"pub const {owner}.{name}: {owner} = {owner} {{ {fields} }}")

    def gap(self):
        if self.lines[-1]:
            self.lines.append("")

    def add(self, head, *body, inline="@inline", access="pub"):
        self.gap()
        if inline:
            self.lines.append(inline)
        line = f"{access} fn {head} {{ {body[0]} }}"
        if len(body) == 1 and len(line) <= WIDTH and "\n" not in line:
            self.lines += [line, ""]
            return
        self.lines.append(f"{access} fn {head} {{")
        self.lines += [f"    {line}" for part in body for line in part.split("\n")]
        self.lines += ["}", ""]


def literal(name, axes, make, room):
    parts = [f"{a}: {make(a)}" for a in axes]
    line = f"{name} {{ {', '.join(parts)} }}"
    if len(line) <= room:
        return line
    return "\n".join([f"{name} {{", *(f"    {p}" for p in parts), "}"])


class Family:
    def __init__(self, out, kind, n):
        self.out, self.kind, self.n = out, kind, n
        self.f, self.t, self.axes = kind.scalar, kind.vec(n), AXES[:n]

    def struct(self):
        start = "0.0" if self.kind.group == "float" else "0"
        self.out.struct(self.t, self.f, self.axes, start, self.kind.listed, self.kind.group == "whole")

    def constants(self):
        zero, one = ("0.0", "1.0") if self.kind.group == "float" else ("0", "1")
        self.out.gap()
        self.out.constant(self.t, "ZERO", [zero] * self.n)
        self.out.constant(self.t, "ONE", [one] * self.n)
        for axis in self.axes:
            self.out.constant(self.t, axis.upper(), [one if a == axis else zero for a in self.axes])
        if self.n == 3 and self.kind.signed:
            for name, (axis, sign) in WAYS.items():
                self.out.constant(self.t, name, [("-" if sign == "-" else "") + one if a == axis else zero for a in self.axes])

    def add(self, name, params, result, *body, **options):
        self.out.add(f"{self.t}.{name}({params}) -> {result}", *body, **options)

    def each(self, name, params, make, result=None):
        result = result or self.t
        head = f"pub fn {self.t}.{name}({params}) -> {result} {{ "
        self.add(name, params, result, literal(result, self.axes, make, WIDTH - len(head) - 2))

    def fold(self, make, sign):
        return f" {sign} ".join(make(a) for a in self.axes)

    def nested(self, call):
        text = f"a.{self.axes[0]}"
        for axis in self.axes[1:]:
            text = f"{call}({text}, a.{axis})"
        return text

    def common(self):
        t, f = self.t, self.f
        pair = f"a: {t}, b: {t}"
        self.constants()
        self.add("new", ", ".join(f"{a}: {f}" for a in self.axes), t, f"{t} {{ {', '.join(self.axes)} }}")
        self.each("splat", f"v: {f}", lambda a: "v")
        self.each("from_array", f"a: [{f}; {self.n}]", lambda a: f"a[{AXES.index(a)}]")
        self.add("to_array", f"a: {t}", f"[{f}; {self.n}]", f"[{', '.join(f'a.{a}' for a in self.axes)}]")
        for name, sign in {"add": "+", "sub": "-", "mul": "*", "div": "/"}.items():
            self.each(name, pair, lambda a: f"a.{a} {sign} b.{a}")
        self.each("scaled", f"a: {t}, s: {f}", lambda a: f"a.{a} * s")
        self.each("add_scaled", f"{pair}, s: {f}", lambda a: f"a.{a} + b.{a} * s")

    def swizzles(self):
        prefix = self.kind.prefix
        if self.n < 4:
            last, wider = AXES[self.n], self.kind.vec(self.n + 1)
            self.add("extend", f"a: {self.t}, {last}: {self.f}", wider, f"{wider} {{ {', '.join(f'{a}: a.{a}' for a in self.axes)}, {last} }}")
        for name in {2: [], 3: ["xy", "xz", "yz"], 4: ["xy", "zw", "xyz"]}[self.n]:
            to = f"{prefix}Vec{len(name)}"
            self.add(name, f"a: {self.t}", to, f"{to} {{ {', '.join(f'{b}: a.{a}' for a, b in zip(name, AXES))} }}")

    def comparisons(self):
        for name, sign in COMPARISONS.items():
            self.each(name, f"a: {self.t}, b: {self.t}", lambda a: f"a.{a} {sign} b.{a}", f"BVec{self.n}")


class Floats(Family):
    def write(self):
        t, f, n, single = self.t, self.f, self.n, self.f == "f32"
        std = f"std.{f}"
        one, pair = f"a: {t}", f"a: {t}, b: {t}"
        low, high, clamp = ("math_min", "math_max", "math_clamp") if single else (f"{std}.min", f"{std}.max", "math_clamp_f64")
        fract, sign = ("bitey.fract", "math_sign") if single else ("math_fract_f64", "math_sign_f64")
        suffix = "f32" if single else ""
        quat = f"{self.kind.prefix}Quat"
        self.common()
        self.each("neg", one, lambda a: f"-a.{a}")
        for name in ["abs", "floor", "ceil", "round", "trunc"]:
            self.each(name, one, lambda a: f"{std}.{name}(a.{a})")
        self.each("fract", one, lambda a: f"{fract}(a.{a})")
        self.each("signum", one, lambda a: f"{sign}(a.{a})")
        self.each("recip", one, lambda a: f"1.0 / a.{a}")
        self.each("rem_floor", pair, lambda a: f"a.{a} - b.{a} * {std}.floor(a.{a} / b.{a})")
        self.each("pow", f"{one}, power: {f}", lambda a: f"{std}.pow(a.{a}, power)")
        self.each("exp", one, lambda a: f"{std}.exp(a.{a})")
        self.each("min", pair, lambda a: f"{low}(a.{a}, b.{a})")
        self.each("max", pair, lambda a: f"{high}(a.{a}, b.{a})")
        self.each("clamp", f"{one}, lo: {t}, hi: {t}", lambda a: f"{clamp}(a.{a}, lo.{a}, hi.{a})")
        self.each("lerp", f"{pair}, t: {f}", lambda a: f"a.{a} + (b.{a} - a.{a}) * t")
        self.add("midpoint", pair, t, "a.lerp(b, 0.5)")
        self.add("dot", pair, f, self.fold(lambda a: f"a.{a} * b.{a}", "+"))
        self.add("length_squared", one, f, "a.dot(a)")
        self.add("length", one, f, f"{std}.sqrt(a.dot(a))")
        self.add("distance", pair, f, "b.sub(a).length()")
        self.add("distance_squared", pair, f, "b.sub(a).length_squared()")
        self.add("max_element", one, f, self.nested(high))
        self.add("min_element", one, f, self.nested(low))
        self.add("sum", one, f, self.fold(lambda a: f"a.{a}", "+"))
        self.add("product", one, f, self.fold(lambda a: f"a.{a}", "*"))
        self.add("is_finite", one, "bool", self.fold(lambda a: f"{std}.is_finite(a.{a})", "&&"))
        self.add("is_normalized", one, "bool", f"{std}.abs(a.length_squared() - 1.0) <= 0.0002{suffix}")
        small, large = ("0.000000000000000000000001f32", "1000000000000000000000000.0f32") if single else ("1e-200", "1e200")
        self.add(
            "normalized_or", f"{one}, fallback: {t}", t,
            "let d = a.dot(a)",
            f"if d > {small} && d < {large} {{ return a.scaled(1.0 / {std}.sqrt(d)) }}",
            f"{t}.normalized_extreme(a, fallback)",
        )
        self.add(
            "normalized_extreme", f"{one}, fallback: {t}", t,
            "let m = a.abs().max_element()",
            "if !a.is_finite() || m == 0.0 { return fallback }",
            f"let b = {t} {{ {', '.join(f'{a}: a.{a} / m' for a in self.axes)} }}",
            "b.scaled(1.0 / b.length())",
            inline="@inline(never)", access="priv",
        )
        self.add("normalized", one, t, f"a.normalized_or({t}.ZERO)")
        self.add("clamp_length", f"{one}, most: {f}", t, "let d = a.dot(a)", f"if d <= most * most {{ a }} else {{ a.scaled(most / {std}.sqrt(d)) }}")
        self.add(
            "move_towards", f"{pair}, step: {f}", t,
            "let d = b.sub(a)", "let l = d.length()", "if l <= step || l == 0.0 { b } else { a.add_scaled(d, step / l) }",
        )
        self.add("near", f"{pair}, tolerance: {f}", "bool", self.fold(lambda a: f"{std}.abs(a.{a} - b.{a}) <= tolerance", "&&"))
        self.add("reflect", f"{one}, normal: {t}", t, "a.add_scaled(normal, -2.0 * a.dot(normal))")
        self.add("project_on", pair, t, "let d = b.dot(b)", f"if d == 0.0 {{ {t}.ZERO }} else {{ b.scaled(a.dot(b) / d) }}")
        self.add("reject_from", pair, t, "a.sub(a.project_on(b))")
        self.add(
            "refract", f"{one}, normal: {t}, eta: {f}", t,
            "let d = normal.dot(a)", "let k = 1.0 - eta * eta * (1.0 - d * d)", f"if k < 0.0 {{ return {t}.ZERO }}",
            f"a.scaled(eta).add_scaled(normal, -(eta * d + {std}.sqrt(k)))", inline="",
        )
        self.comparisons()
        self.swizzles()
        if n == 2:
            self.flat(std)
        if n == 3:
            self.solid(std, clamp if single else f"{std}.clamp", quat)
        whole, double = f"IVec{n}", f"DVec{n}"
        self.each("to_ivec", one, lambda a: f"{std}.floor(a.{a}).to_i32_sat()", whole)
        if single:
            self.each("to_double", one, lambda a: f"a.{a}.to_f64()", double)
        else:
            self.each("to_vec", one, lambda a: f"a.{a}.to_f32()", f"Vec{n}")
            self.each("from_vec", f"v: Vec{n}", lambda a: f"v.{a}.to_f64()")
            self.each("from_ivec", f"v: {whole}", lambda a: f"v.{a}.to_f64()")

    def flat(self, std):
        t, f, solid = self.t, self.f, self.kind.vec(3)
        self.add("from_angle", f"angle: {f}", t, f"let (s, c) = {std}.sin_cos(angle)", f"{t} {{ x: c, y: s }}")
        self.add("angle", f"a: {t}", f, f"{std}.atan2(a.y, a.x)")
        self.add("angle_to", f"a: {t}, b: {t}", f, f"{std}.atan2(a.cross(b), a.dot(b))")
        self.add("perp", f"a: {t}", t, f"{t} {{ x: -a.y, y: a.x }}")
        self.add("cross", f"a: {t}, b: {t}", f, "a.x * b.y - a.y * b.x")
        self.add("rotated", f"a: {t}, angle: {f}", t, f"let (s, c) = {std}.sin_cos(angle)", f"{t} {{ x: a.x * c - a.y * s, y: a.x * s + a.y * c }}")
        self.add("x0y", f"a: {t}", solid, f"{solid} {{ x: a.x, y: 0.0, z: a.y }}")

    def solid(self, std, clamp, quat):
        t, f = self.t, self.f
        self.add("cross", f"a: {t}, b: {t}", t, f"{t} {{ x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x }}")
        self.add("angle_to", f"a: {t}, b: {t}", f, f"{std}.atan2(a.cross(b).length(), a.dot(b))")
        self.add(
            "any_perpendicular", f"a: {t}", t,
            "let (x, y, z) = (a.x.abs(), a.y.abs(), a.z.abs())",
            f"let side = if x <= y && x <= z {{ {t}.X }} else if y <= z {{ {t}.Y }} else {{ {t}.Z }}",
            f"a.cross(side).normalized_or({t}.X)",
        )
        self.add(
            "slerp", f"a: {t}, b: {t}, t: {f}", t,
            "let (la, lb) = (a.length(), b.length())",
            "if !(la > 0.0) || !(lb > 0.0) { return a.lerp(b, t) }",
            "let (from_way, to_way) = (a.scaled(1.0 / la), b.scaled(1.0 / lb))",
            f"let turn = {quat}.IDENTITY.slerp({quat}.from_rotation_arc(from_way, to_way), t)",
            "turn.rotate(from_way).normalized_or(from_way).scaled(la + (lb - la) * t)", inline="",
        )
        self.add(
            "rotated_towards", f"a: {t}, b: {t}, angle: {f}", t,
            "let between = a.angle_to(b)",
            "if !(between > 0.0) { return a }",
            "let axis = a.cross(b).normalized_or(a.any_perpendicular())",
            f"{quat}.from_axis_angle(axis, {clamp}(angle, between - {std}.PI, between)).rotate(a)", inline="",
        )


class Wholes(Family):
    def write(self):
        t, f, n, kind = self.t, self.f, self.n, self.kind
        wide, long, signed = kind.wide, kind.long, kind.signed
        one, pair = f"a: {t}", f"a: {t}, b: {t}"
        self.common()
        if signed:
            self.each("neg", one, lambda a: f"-a.{a}")
            self.each("abs", one, lambda a: f"if a.{a} < 0 {{ -a.{a} }} else {{ a.{a} }}")
        self.each("min", pair, lambda a: f"if a.{a} < b.{a} {{ a.{a} }} else {{ b.{a} }}")
        self.each("max", pair, lambda a: f"if a.{a} > b.{a} {{ a.{a} }} else {{ b.{a} }}")
        self.add("clamp", f"{one}, lo: {t}, hi: {t}", t, "a.max(lo).min(hi)")
        self.add("dot", pair, wide, self.fold(lambda a: f"{cast(f'a.{a}', f, wide)} * {cast(f'b.{a}', f, wide)}", "+"))
        self.add("length_squared", one, wide, "a.dot(a)")
        if kind.whole:
            self.add("distance_squared", pair, wide, "a.to_whole().distance_squared(b.to_whole())")
            self.add("steps_to", pair, wide, "a.to_whole().steps_to(b.to_whole())")
        else:
            self.add("distance_squared", pair, wide, "a.max(b).sub(a.min(b)).length_squared()")
            self.add("steps_to", pair, wide, "a.max(b).sub(a.min(b)).sum()")
        self.add("max_element", one, f, self.nested("std.num.max"))
        self.add("min_element", one, f, self.nested("std.num.min"))
        self.add("sum", one, wide, self.fold(lambda a: cast(f"a.{a}", f, wide), "+"))
        self.add("product", one, long, self.fold(lambda a: cast(f"a.{a}", f, long), "*"))
        if signed:
            self.each("div_floor", f"{one}, s: {f}", lambda a: f"math_div_floor_{f}(a.{a}, s)")
            self.each("rem_floor", f"{one}, s: {f}", lambda a: f"math_rem_floor_{f}(a.{a}, s)")
        else:
            self.each("div_floor", f"{one}, s: {f}", lambda a: f"a.{a} / s")
            self.each("rem_floor", f"{one}, s: {f}", lambda a: f"a.{a} % s")
        self.comparisons()
        self.swizzles()
        self.each("to_vec", one, lambda a: f"a.{a}.to_f32()", f"Vec{n}")
        self.each("to_double", one, lambda a: f"a.{a}.to_f64()", f"DVec{n}")
        if wide != long:
            self.each("to_long", one, lambda a: f"a.{a}.to_{long}()", f"{long[0].upper()}64Vec{n}")
        if kind.whole:
            lo, hi = (f"std.{f}.{end}.to_{wide}()" for end in ("MIN", "MAX"))
            self.each("to_whole", one, lambda a: f"a.{a}.to_{wide}()", f"{kind.whole}Vec{n}")
            self.each("from_whole", f"v: {kind.whole}Vec{n}", lambda a: f"std.num.clamp(v.{a}, {lo if signed else 0}, {hi}).to_{f}()")


def floats_file(kind):
    out = File()
    families = [Floats(out, kind, n) for n in (2, 3, 4)]
    for family in families:
        family.struct()
    if kind.scalar == "f32":
        out.add("math_sign(x: f32) -> f32", "if x > 0.0 { 1.0 } else if x < 0.0 { -1.0 } else { x }", access="priv")
    else:
        out.add("math_sign_f64(x: f64) -> f64", "if x > 0.0 { 1.0 } else if x < 0.0 { -1.0 } else { x }", access="priv")
        out.add("math_clamp_f64(x: f64, lo: f64, hi: f64) -> f64", "if x < lo { lo } else if x > hi { hi } else { x }", access="priv")
        out.add(
            "math_fract_f64(x: f64) -> f64",
            "let part = x - std.f64.floor(x)", "if part < 1.0 { part } else { 0.9999999999999999 }", access="priv",
        )
    for family in families:
        family.write()
    return out.text()


def wholes_file(kind):
    out, f = File(), kind.scalar
    families = [Wholes(out, kind, n) for n in (2, 3, 4)]
    for family in families:
        family.struct()
    if kind.signed:
        out.add(
            f"math_div_floor_{f}(a: {f}, b: {f}) -> {f}",
            "let q = a / b", "if a % b != 0 && (a < 0) != (b < 0) { q - 1 } else { q }", access="priv",
        )
        out.add(f"math_rem_floor_{f}(a: {f}, b: {f}) -> {f}", f"a - math_div_floor_{f}(a, b) * b", access="priv")
    for family in families:
        family.write()
    return out.text()


def bools_file():
    out = File()
    kinds = [Family(out, Kind("bool", "B", "bool"), n) for n in (2, 3, 4)]
    for b in kinds:
        out.struct(b.t, "bool", b.axes, "false", False, True)
    out.add("math_bit(on: bool) -> u64", "if on { 1 } else { 0 }", access="priv")
    for b in kinds:
        t, one, pair = b.t, f"a: {b.t}", f"a: {b.t}, b: {b.t}"
        b.add("new", ", ".join(f"{a}: bool" for a in b.axes), t, f"{t} {{ {', '.join(b.axes)} }}")
        b.each("splat", "v: bool", lambda a: "v")
        b.each("from_array", f"a: [bool; {b.n}]", lambda a: f"a[{AXES.index(a)}]")
        b.add("to_array", one, f"[bool; {b.n}]", f"[{', '.join(f'a.{a}' for a in b.axes)}]")
        b.add("any", one, "bool", b.fold(lambda a: f"a.{a}", "||"))
        b.add("all", one, "bool", b.fold(lambda a: f"a.{a}", "&&"))
        b.add("count", one, "u64", b.fold(lambda a: f"math_bit(a.{a})", "+"))
        b.each("both", pair, lambda a: f"a.{a} && b.{a}")
        b.each("either", pair, lambda a: f"a.{a} || b.{a}")
        b.each("flipped", one, lambda a: f"!a.{a}")
        b.each("pick", f"m: {t}, yes: Vec{b.n}, no: Vec{b.n}", lambda a: f"if m.{a} {{ yes.{a} }} else {{ no.{a} }}", f"Vec{b.n}")
    return out.text()


def matrices_file(kind):
    text = (HERE / "matrices.txt").read_text()
    single = kind.scalar == "f32"
    keep = "single" if single else "double"
    lines, only = [], ""
    for line in text.splitlines():
        if line.startswith("="):
            only = line[1:].strip()
        elif not only or only == keep:
            lines.append(line)
    text = "\n".join(lines).rstrip("\n") + "\n"
    return text.replace("@@", "" if single else "D").replace("%%", kind.scalar).replace("$$", "" if single else "_f64")


files = {}
for kind in KINDS:
    files[f"vectors_{kind.scalar}.blood"] = floats_file(kind) if kind.group == "float" else wholes_file(kind)
files["vectors_bool.blood"] = bools_file()
for kind in KINDS[:2]:
    files[f"matrices_{kind.scalar}.blood"] = matrices_file(kind)

generated.write_or_check("vectors", {OUT / name: text for name, text in files.items()})
