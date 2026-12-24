import math
import pathlib

import generated

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = ROOT / "tools/palettes"
OUT = ROOT / "pkg/bitey/color"


def linear(byte):
    x = byte / 255
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4


def constant(name, code):
    r, g, b = (linear(int(code[i : i + 2], 16)) for i in (0, 2, 4))
    return f"pub const {name}: bitey.Color = bitey.Color {{ r: {r:.8f}, g: {g:.8f}, b: {b:.8f}, a: 1.0 }}"


def css():
    rows = [line.split() for line in (HERE / "css.txt").read_text().splitlines()]
    rows.sort()
    lines = ["namespace bitey.css", ""]
    lines += [constant(name.upper(), code) for name, code in rows]
    lines += ["", f"pub const NAMES: [str; {len(rows)}] = ["]
    lines += [f'    "{name}"' for name, _ in rows]
    lines += ["]", f"pub const CODES: [u32; {len(rows)}] = ["]
    lines += [f"    0x{code.upper()}" for _, code in rows]
    lines += ["]", ""]
    return "\n".join(lines)


STEPS = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
LIGHT = [0.975, 0.945, 0.89, 0.82, 0.74, 0.655, 0.57, 0.485, 0.4, 0.32, 0.23]
STRONG = [0.55, 0.6, 0.7, 0.82, 0.93, 1.0, 1.0, 0.97, 0.92, 0.85, 0.78]
HUES = {
    "rose": 10, "red": 27, "orange": 48, "amber": 72, "yellow": 100, "lime": 125, "green": 146, "emerald": 162, "teal": 182,
    "cyan": 208, "sky": 235, "blue": 260, "indigo": 277, "violet": 294, "purple": 310, "magenta": 328, "pink": 352,
}
GRAYS = {"gray": (0, 0.0), "cool": (255, 0.022), "warm": (65, 0.014), "moss": (130, 0.016), "plum": (320, 0.018)}


def rgb(light, chroma, hue):
    a, b = chroma * math.cos(math.radians(hue)), chroma * math.sin(math.radians(hue))
    x = (light + 0.3963377774 * a + 0.2158037573 * b) ** 3
    y = (light - 0.1055613458 * a - 0.0638541728 * b) ** 3
    z = (light - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (
        4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
        -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
        -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z,
    )


def widest(light, hue):
    low, high = 0.0, 0.4
    for _ in range(40):
        half = (low + high) / 2
        if all(-1e-6 <= c <= 1 + 1e-6 for c in rgb(light, half, hue)):
            low = half
        else:
            high = half
    return low


def code_of(color):
    out = ""
    for c in color:
        c = min(max(c, 0.0), 1.0)
        out += f"{round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)):02x}"
    return out


def families():
    for name, hue in HUES.items():
        yield name, [code_of(rgb(x, min(widest(x, hue) * 0.94 * s, 0.24), hue)) for x, s in zip(LIGHT, STRONG, strict=True)]
    for name, (hue, chroma) in GRAYS.items():
        yield name, [code_of(rgb(x, min(chroma * s, widest(x, hue)), hue)) for x, s in zip(LIGHT, STRONG, strict=True)]


def shades():
    rows = list(families())
    lines = ["namespace bitey.shades", ""]
    for name, codes in rows:
        lines += [constant(f"{name.upper()}_{step}", code) for step, code in zip(STEPS, codes, strict=True)]
    lines += ["", f"pub const STEPS: [u32; {len(STEPS)}] = [{', '.join(map(str, STEPS))}]"]
    lines += [f"pub const FAMILIES: [str; {len(rows)}] = ["]
    lines += [f'    "{name}"' for name, _ in rows]
    lines += ["]", f"pub const CODES: [u32; {len(rows) * len(STEPS)}] = ["]
    lines += ["    " + ", ".join(f"0x{code.upper()}" for code in codes) for _, codes in rows]
    lines += ["]", ""]
    return "\n".join(lines)


generated.write_or_check("palettes", {OUT / "css.blood": css(), OUT / "shades.blood": shades()})
