from dataclasses import dataclass, field

import bpy
from nodes import Nodes, rgb

ORANGE = "CC3F0A"
BONE = "D9D2C2"
CHARCOAL = "25282B"
TEAL = "1F6A6E"
SLATE = "48545C"
YELLOW = "D99A16"
INK = "15171A"

DUST = rgb("9A8365")
GRIME = rgb("2B241D")
RUST = rgb("6E351A")
STEEL = rgb("9A9C9C")

ROUND = 0.006


@dataclass
class Look:
    nodes: Nodes
    color: object
    roughness: object
    metallic: object = 0.0
    height: object = 0.0
    glow: object = (0.0, 0.0, 0.0)
    round: float = ROUND
    extra: dict = field(default_factory=dict)


LOOKS = {}
LOOKS_BY = {}
MADE = {}


def look(make):
    LOOKS[make.__name__] = make
    return make


def material(name, *rest, **how):
    key = " ".join([name, *map(str, rest), *(f"{k}={v}" for k, v in how.items())])
    if key in MADE:
        return MADE[key][0]
    made = bpy.data.materials.new(key[:60])
    made.use_nodes = True
    made.node_tree.nodes.clear()
    found = LOOKS[name](Nodes(made.node_tree), *rest, **how)
    MADE[key] = (made, found)
    LOOKS_BY[id(found)] = name
    return made


def look_of(made):
    return next(found for own, found in MADE.values() if own == made)


def forget():
    MADE.clear()
    LOOKS_BY.clear()


def soiled(n, color, roughness, *, dirt=0.6, dust=0.0, reach=0.6):
    hollow = n.step(1.0 - n.open(0.12) + (n.noise(7.0, 5.0, 0.6) - 0.5) * 0.5, 0.25, 0.8) * dirt
    color = n.tint(color, GRIME, hollow * 0.8)
    roughness = n.mix(roughness, 0.85, hollow)
    if dust > 0.0:
        z = n.parts(n.place)[2]
        cover = n.step((n.noise(3.0, 6.0, 0.65, at=n.place) - 0.5) * 0.9 + 1.0 - z / reach, 0.1, 1.1) * dust
        cover = n.clamp(cover + n.step(n.up, 0.6, 1.0) * n.step(n.noise(2.2, 5.0, 0.6, at=n.place), 0.45, 0.75) * dust * 0.35)
        color = n.tint(color, DUST, cover * 0.85)
        roughness = n.mix(roughness, 0.92, cover)
    return color, roughness


@look
def paint(n, code, wear=0.35, rough=0.36, dirt=0.6, dust=0.0, reach=0.6, rust=0.0, size=0.012, under="steel"):
    base = rgb(code)
    tone = 0.9 + (n.noise(1.6, 4.0, 0.6) - 0.5) * 0.45 + (n.seed - 0.5) * 0.08
    color = n.shade(base, tone)
    edge = n.edge(size)
    ragged = (n.noise(14.0, 6.0, 0.7) - 0.5) * 1.9
    broken = edge + ragged
    line = 1.05 - wear
    chip = n.high(n.step(broken, line, line + 0.05), n.step(n.noise(21.0, 5.0, 0.65), 0.73, 0.75) * min(wear * 2.0, 1.0))
    halo = n.step(broken, line - 0.22, line)
    color = n.tint(color, n.shade(base, 1.35), halo * 0.35)
    scuff = n.step(n.noise(1.0, 6.0, 0.75, at=n.vector(*[a * b for a, b in zip(n.parts(n.spot), (3.0, 60.0, 9.0))])), 0.62, 0.8)
    roughness = rough + (n.noise(5.0, 5.0, 0.65) - 0.5) * 0.26 + scuff * 0.12
    color, roughness = soiled(n, color, roughness, dirt=dirt, dust=dust, reach=reach)
    metallic = 0.0
    if rust > 0.0:
        x, y, z = n.parts(n.place)
        runs = n.noise(1.0, 5.0, 0.6, at=n.vector(x * 7.0, y * 7.0, z * 0.7))
        old = n.step(runs * 0.6 + n.noise(1.4, 6.0, 0.7, at=n.place) * 0.6 + edge * 0.25, 0.86 - rust * 0.25, 1.02 - rust * 0.25)
        color = n.tint(color, n.shade(RUST, 0.7 + n.noise(30.0, 4.0, 0.7) * 0.9), old)
        roughness = n.mix(roughness, 0.9, old)
        chip = chip * (1.0 - old)
    bare = STEEL if under == "steel" else rgb(under)
    color = n.tint(color, n.shade(bare, 0.55 + n.noise(18.0, 4.0) * 0.7), chip)
    roughness = n.mix(roughness, 0.42 if under == "steel" else 0.75, chip)
    if under == "steel":
        metallic = chip * 0.9
    height = chip * -0.0007 + n.noise(260.0, 1.0) * 0.00005 + (n.noise(2.6, 2.0) - 0.5) * 0.002
    return Look(n, color, roughness, metallic, height)


@look
def body(n, code, second):
    x, y, z = n.parts(n.place)
    base = n.shade(rgb(code), 0.95 + (n.noise(1.2, 3.0) - 0.5) * 0.18)
    side = abs(x)
    stripe = n.step(0.2 - side, -0.0015, 0.0015) * n.step(side - 0.045, -0.0015, 0.0015)
    roof = n.step(z - 1.385, -0.002, 0.002)
    sill = n.step(0.545 - z + y * 0.0, -0.0015, 0.0015) * n.step(side - 0.6, -0.01, 0.01)
    light = n.high(n.high(stripe, roof), sill)
    color = n.tint(base, rgb(second), light)
    broken = n.edge(0.01) + (n.noise(17.0, 6.0, 0.7) - 0.5) * 1.8
    chip = n.high(n.step(broken, 0.92, 0.96), n.step(n.noise(34.0, 4.0, 0.6), 0.745, 0.76) * n.step(0.8 - z, 0.0, 0.3))
    roughness = 0.24 + (n.noise(3.0, 5.0, 0.7) - 0.5) * 0.2
    splash = n.noise(5.0, 6.0, 0.7, at=n.vector(x * 1.4, y * 0.8 + z * 1.2, z * 2.2))
    dust = n.step(splash * 1.15 + (0.62 - z) * 1.25, 0.62, 1.0) * 0.8
    mist = n.step(n.noise(1.7, 6.0, 0.7), 0.35, 0.8) * 0.12
    cover = n.clamp(dust + mist)
    hollow = n.step(1.0 - n.open(0.05), 0.35, 0.9)
    color = n.tint(color, DUST, cover)
    color = n.tint(color, GRIME, hollow * 0.8)
    color = n.tint(color, n.shade(STEEL, 0.5), chip)
    roughness = n.mix(n.mix(roughness, 0.9, cover), 0.8, hollow)
    roughness = n.mix(roughness, 0.45, chip)
    height = chip * -0.0005 + (n.noise(1.6, 2.0) - 0.5) * 0.0016
    return Look(n, color, roughness, chip * 0.8, height, round=0.009)


@look
def plastic(n, code=CHARCOAL, rough=0.62, dust=0.5, reach=0.5, dirt=0.4):
    edge = n.edge(0.008)
    scuff = n.step(edge * 0.8 + (n.noise(11.0, 6.0, 0.7) - 0.5) * 1.4, 0.55, 0.9)
    color = n.shade(rgb(code), 0.85 + (n.noise(3.0, 4.0, 0.6) - 0.5) * 0.5)
    color = n.tint(color, n.shade(rgb(code), 2.6), scuff * 0.45)
    roughness = rough + (n.noise(6.0, 5.0, 0.7) - 0.5) * 0.25
    color, roughness = soiled(n, color, roughness, dirt=dirt, dust=dust, reach=reach)
    return Look(n, color, roughness, 0.0, n.noise(420.0, 2.0) * 0.00012, round=0.008)


@look
def rubber(n, dust=0.5):
    hollow = n.step(1.0 - n.open(0.03) + (n.noise(12.0, 5.0, 0.7) - 0.5) * 0.7, 0.3, 0.9)
    color = n.shade(rgb("1B1C1E"), 0.8 + n.noise(9.0, 5.0, 0.7) * 0.7)
    color = n.tint(color, DUST, n.clamp(hollow * 0.55 + n.step(n.noise(4.0, 5.0, 0.7), 0.4, 0.8) * 0.28) * dust)
    return Look(n, color, 0.86 + (n.noise(8.0, 4.0) - 0.5) * 0.16, 0.0, n.noise(160.0, 3.0) * 0.0002, round=0.005)


@look
def metal(n, code="8D9296", rough=0.34, rust=0.0, dirt=0.7):
    x, y, z = n.parts(n.spot)
    brushed = n.noise(1.0, 4.0, 0.7, at=n.vector(x * 4.0, y * 90.0, z * 90.0))
    color = n.shade(rgb(code), 0.72 + brushed * 0.5)
    roughness = rough + (brushed - 0.5) * 0.18 + (n.noise(6.0, 5.0, 0.7) - 0.5) * 0.24
    metallic = 1.0
    color, roughness = soiled(n, color, roughness, dirt=dirt)
    if rust > 0.0:
        old = n.step(n.noise(5.0, 7.0, 0.72) + (1.0 - n.open(0.1)) * 0.25, 0.68 - rust * 0.3, 0.8 - rust * 0.3)
        color = n.tint(color, n.shade(RUST, 0.6 + n.noise(40.0, 4.0, 0.7)), old)
        roughness = n.mix(roughness, 0.92, old)
        metallic = 1.0 - old * 0.95
    return Look(n, color, roughness, metallic, brushed * 0.00012 + n.noise(30.0, 4.0, 0.7) * 0.0002)


@look
def wood(n, light="C49A62", dark="7A5230", old=0.35):
    x, y, z = n.parts(n.spot)
    bent = n.noise(1.6, 2.0, 0.5) * 0.12
    long = n.vector(x * 1.1, (y + bent) * 13.0, (z + bent) * 13.0)
    rings = n.noise(1.0, 3.0, 0.55, at=long, bend=0.6)
    wave = abs(n.math("SINE", rings * 34.0))
    pores = n.noise(1.0, 3.0, 0.7, at=n.vector(x * 9.0, y * 260.0, z * 260.0))
    grain = n.clamp(wave * 0.55 + pores * 0.5)
    color = n.tint(rgb(light), rgb(dark), n.step(grain, 0.15, 1.0) * 0.75)
    color = n.shade(color, 0.78 + n.seed * 0.44)
    grey = n.step(n.noise(2.4, 6.0, 0.7), 0.42, 0.8) * old
    color = n.tint(color, rgb("7D7468"), grey)
    edge = n.step(n.edge(0.008) + (n.noise(16.0, 5.0, 0.7) - 0.5) * 1.2, 0.5, 0.9)
    color = n.tint(color, rgb("D8B987"), edge * 0.55)
    color, roughness = soiled(n, color, 0.72 + (grain - 0.5) * 0.2, dirt=0.75)
    split = n.step(n.noise(1.0, 2.0, 0.5, at=n.vector(x * 0.8, y * 24.0, z * 24.0)), 0.7, 0.74)
    color = n.tint(color, GRIME, split * 0.7)
    height = grain * -0.0009 + split * -0.0025 + edge * -0.0008
    return Look(n, color, roughness, 0.0, height, round=0.005)


@look
def card(n, code="B4854F", dirt=0.45):
    x, y, z = n.parts(n.spot)
    fiber = n.noise(1.0, 4.0, 0.7, at=n.vector(x * 26.0, y * 70.0, z * 26.0))
    flutes = n.math("SINE", x * 900.0) * 0.5 + 0.5
    color = n.shade(rgb(code), 0.84 + fiber * 0.24 + flutes * 0.03 + (n.seed - 0.5) * 0.12)
    crease = n.step(n.edge(0.014) + (n.noise(9.0, 6.0, 0.72) - 0.5) * 1.5, 0.45, 0.95)
    color = n.tint(color, rgb("DDBD8C"), crease * 0.6)
    damp = n.step(n.noise(1.9, 4.0, 0.6), 0.56, 0.6)
    color = n.shade(color, 1.0 - damp * 0.14)
    color, roughness = soiled(n, color, 0.88, dirt=dirt)
    height = (n.noise(5.0, 3.0, 0.5) - 0.5) * 0.006 + crease * -0.0012 + flutes * 0.00012
    return Look(n, color, roughness, 0.0, height, round=0.008)


@look
def tape(n):
    x, y, z = n.parts(n.spot)
    folds = n.noise(1.0, 3.0, 0.6, at=n.vector(x * 7.0, y * 40.0, z * 40.0))
    color = n.shade(rgb("A97A3E"), 0.8 + folds * 0.45)
    return Look(n, color, 0.22 + folds * 0.2, 0.0, folds * 0.0006, round=0.001)


@look
def paper(n):
    color = n.shade(rgb("E4E0D6"), 0.86 + n.noise(3.0, 5.0, 0.7) * 0.2)
    return Look(n, color, 0.7, 0.0, n.noise(12.0, 3.0) * 0.0003, round=0.001)


@look
def ink(n, code=INK, wear=0.3, rough=0.55):
    gone = n.step(n.noise(23.0, 6.0, 0.72, at=n.place), 0.78 - wear * 0.35, 0.82 - wear * 0.35)
    color = n.tint(rgb(code), n.shade(rgb(code), 0.55), gone)
    return Look(n, color, n.mix(rough, 0.85, gone), 0.0, 0.0, round=0.001)


@look
def stripes(n, first=YELLOW, second=INK, width=0.12, wear=0.35, rough=0.45):
    x, y, z = n.parts(n.place)
    wave = n.math("PINGPONG", (x + y + z) / width, 1.0)
    color = n.tint(rgb(first), rgb(second), n.step(wave, 0.49, 0.51))
    chip = n.step(n.edge(0.012) + (n.noise(15.0, 6.0, 0.72) - 0.5) * 2.0, 1.02 - wear, 1.08 - wear)
    color = n.tint(color, n.shade(STEEL, 0.5), chip)
    color, roughness = soiled(n, color, n.mix(rough, 0.6, chip), dirt=0.6)
    return Look(n, color, roughness, chip * 0.6, chip * -0.0006)


@look
def foam(n, code="D9500F", rough=0.5):
    scuff = n.step(n.edge(0.02) * 0.6 + (n.noise(8.0, 6.0, 0.72, at=n.place) - 0.5) * 1.5, 0.42, 0.75)
    color = n.shade(rgb(code), 0.86 + n.noise(3.0, 4.0) * 0.26)
    color = n.tint(color, rgb("3A3029"), scuff * 0.6)
    color, roughness = soiled(n, color, n.mix(rough, 0.8, scuff), dirt=0.5, dust=0.45, reach=0.25)
    return Look(n, color, roughness, 0.0, n.noise(140.0, 2.0) * 0.00015, round=0.008)


@look
def reflector(n):
    scuff = n.step(n.noise(11.0, 6.0, 0.72, at=n.place), 0.55, 0.68)
    color = n.tint(rgb("E9E9E4"), rgb("8B8378"), scuff * 0.7)
    return Look(n, color, n.mix(0.28, 0.75, scuff), 0.0, 0.0, round=0.002)


@look
def glass(n):
    smear = n.step(n.noise(2.6, 6.0, 0.7), 0.4, 0.85)
    z = n.parts(n.place)[2]
    dust = n.step(n.noise(6.0, 6.0, 0.72, at=n.place) + (1.05 - z) * 1.1, 0.62, 1.0) * 0.4
    color = n.tint(rgb("0B0F12"), DUST, dust + smear * 0.02)
    return Look(n, color, 0.05 + smear * 0.09 + dust * 0.6, 0.0, 0.0, round=0.002)


@look
def lamp(n, code="FFF1D6", strength=1.0, ribs=60.0):
    x, y, z = n.parts(n.place)
    rib = abs(n.math("SINE", x * ribs * 3.1416))
    color = n.shade(rgb(code), 0.55 + rib * 0.3)
    return Look(n, color, 0.12, 0.0, rib * 0.0015, glow=n.shade(rgb(code), (0.5 + rib * 0.5) * strength), round=0.002)


@look
def tail(n, code="C4160C", strength=0.55):
    x, y, z = n.parts(n.place)
    ribs = abs(n.math("SINE", x * 230.0)) * 0.5 + abs(n.math("SINE", z * 230.0)) * 0.5
    color = n.shade(rgb(code), 0.35 + ribs * 0.4)
    return Look(n, color, 0.14, 0.0, ribs * 0.0008, glow=n.shade(rgb(code), (0.3 + ribs * 0.7) * strength), round=0.003)


@look
def concrete(n, code="8F8A80", dirt=0.6, rough=0.84):
    at = n.place
    cloud = n.noise(0.9, 7.0, 0.62, at=at)
    grit = n.noise(38.0, 4.0, 0.7, at=at)
    holes = n.step(n.cells(16.0, at=at), 0.16, 0.05) * n.step(n.noise(3.0, 3.0, at=at), 0.45, 0.6)
    color = n.shade(rgb(code), 0.62 + cloud * 0.55 + (grit - 0.5) * 0.3)
    chip = n.step(n.edge(0.03) + (n.noise(7.0, 6.0, 0.7, at=at) - 0.5) * 1.6, 0.75, 0.95)
    color = n.tint(color, n.shade(rgb("B3AB9C"), 0.8 + grit * 0.4), chip * 0.7)
    color = n.shade(color, 1.0 - holes * 0.55)
    x, y, z = n.parts(at)
    runs = n.step(n.noise(1.0, 5.0, 0.65, at=n.vector(x * 9.0, y * 9.0, z * 0.9)), 0.52, 0.75)
    color = n.shade(color, 1.0 - runs * 0.35)
    color, roughness = soiled(n, color, rough + (cloud - 0.5) * 0.15, dirt=dirt, dust=0.25, reach=0.3)
    height = holes * -0.006 + chip * -0.006 + grit * 0.0014 + cloud * 0.004
    return Look(n, color, roughness, 0.0, height, round=0.02)


@look
def slab(n, half, seed, puddles, cracks, marks, line):
    x, y, z = n.parts(n.place)
    at = n.vector(x + seed * 31.7, y - seed * 17.3, 0.0)
    rim = half - n.high(abs(x), abs(y))
    cloud = n.noise(0.35, 8.0, 0.62, at=at)
    broad = n.noise(0.16, 3.0, 0.5, at=at)
    grit = n.noise(46.0, 4.0, 0.72, at=at)
    stones = n.cells(75.0, at=at)
    swirl = n.noise(2.2, 6.0, 0.68, at=at, bend=0.8)
    color = n.shade(rgb("6E6A62"), 0.42 + cloud * 0.78 + (swirl - 0.5) * 0.42 + (grit - 0.5) * 0.46)
    color = n.tint(color, rgb("A59A86"), n.step(broad, 0.45, 0.72) * 0.3)
    stain = n.step(n.noise(0.55, 7.0, 0.7, at=n.vector(x * 1.0 - seed * 8.0, y * 0.6, seed)), 0.52, 0.72)
    color = n.shade(color, 1.0 - stain * 0.34)
    bare = n.step(n.noise(1.1, 7.0, 0.7, at=at), 0.54, 0.64)
    pebble = n.step(stones, 0.55, 0.25)
    color = n.tint(color, n.shade(rgb("6A6660"), 0.6 + n.noise(75.0, 1.0, at=at) * 1.1), bare * pebble * 0.8)
    roughness = 0.8 + (cloud - 0.5) * 0.25 - bare * 0.08
    height = cloud * 0.012 + grit * 0.0012 - bare * 0.0024 + bare * pebble * 0.002

    oil = n.step(n.noise(0.7, 4.0, 0.6, at=n.vector(x + seed * 3.1, y + seed * 9.7, 0.0)), 0.655, 0.72)
    color = n.shade(color, 1.0 - oil * 0.62)
    roughness = roughness - oil * 0.34

    bent = n.vector(x + (swirl - 0.5) * 0.28, y + (cloud - 0.5) * 0.7, 0.0)
    gap = n.cracks(0.30, at=n.vector(*[a + b for a, b in zip(n.parts(bent), (seed * 5.3, seed * 2.9, 0.0))]))
    thin = n.step(gap, 0.0042, 0.0006) * n.step(n.noise(0.5, 3.0, at=at), 0.44, 0.56) * cracks
    fine = n.step(n.cracks(1.7, at=n.vector(x + (swirl - 0.5) * 0.5 + seed, y + (cloud - 0.5) * 0.6, 0.0)), 0.006, 0.0)
    thin = n.high(thin, fine * n.step(n.noise(0.6, 4.0, at=n.vector(x, y, seed + 4.0)), 0.55, 0.66) * 0.55)
    color = n.shade(color, 1.0 - thin * 0.82)
    height = height - thin * 0.012

    if marks > 0.0:
        track = 0.0
        for k in range(int(marks)):
            way = 0.55 + k * 1.9 + seed
            across = x * n.math("COSINE", way) + y * n.math("SINE", way) + n.math("SINE", (y - x) * 0.32 + way) * 0.55 - (k - 1.0) * 0.8
            for shift in (-0.76, 0.76):
                own = n.step(abs(across - shift), 0.13, 0.1)
                ribs = 0.6 + 0.4 * n.step(n.math("PINGPONG", (across - shift) / 0.05, 1.0), 0.25, 0.4)
                track = n.high(track, own * ribs * n.step(n.noise(0.5, 6.0, 0.7, at=n.vector(x, y, way)), 0.4, 0.62))
        color = n.shade(color, 1.0 - track * 0.66)
        roughness = roughness - track * 0.12

    if line:
        band = n.step(abs(x - half + 0.62), 0.076, 0.072)
        worn = n.step(n.noise(5.0, 7.0, 0.74, at=at) + bare * 0.1, 0.6, 0.53)
        print_ = band * worn
        color = n.tint(color, n.shade(rgb("D9A21E"), 0.72 + grit * 0.4), print_ * 0.92)
        roughness = n.mix(roughness, 0.6, print_)
        height = height + print_ * 0.0008

    seam = n.step(rim + (n.noise(9.0, 5.0, 0.7, at=at) - 0.5) * 0.03, 0.016, 0.008)
    rough_rim = n.step(rim + (n.noise(5.0, 6.0, 0.7, at=at) - 0.5) * 0.14, 0.045, 0.0)
    color = n.shade(color, 1.0 - rough_rim * 0.3)
    color = n.tint(color, rgb("1D1A16"), seam)
    height = height - seam * 0.014 - rough_rim * 0.004

    if puddles > 0.0:
        basin = n.noise(0.42, 4.0, 0.52, at=n.vector(x - seed * 7.0, y + seed * 23.0, 0.0)) - n.step(rim, 0.7, 0.0) * 0.5
        line_ = 0.62 - puddles * 0.12
        wet = n.step(basin, line_ - 0.07, line_)
        deep = n.step(basin, line_ - 0.004, line_ + 0.012)
        color = n.shade(color, 1.0 - wet * 0.45)
        color = n.tint(color, rgb("1E1B17"), deep * 0.55)
        roughness = n.mix(n.mix(roughness, 0.42, wet), 0.025, deep)
        height = n.mix(height, 0.006, deep)
    return Look(n, color, roughness, 0.0, height, round=0.0)


@look
def brick(n, code="7A4632"):
    x, y, z = n.parts(n.place)
    wall = n.node("ShaderNodeTexBrick", {"Vector": n.vector(x + y, z, 0.0), "Scale": 1.0, "Mortar Size": 0.008, "Mortar Smooth": 0.3, "Brick Width": 0.25, "Row Height": 0.075, "Color1": (0.0, 0.0, 0.0), "Color2": (1.0, 1.0, 1.0)})
    mortar, own = n.out(wall, 1), n.parts(n.out(wall))[0]
    color = n.shade(rgb(code), 0.55 + own * 0.55 + (n.noise(0.5, 7.0, 0.65, at=n.place) - 0.5) * 0.7)
    color = n.tint(color, rgb("9A9184"), mortar)
    runs = n.step(n.noise(1.0, 5.0, 0.65, at=n.vector(x * 4.0, y * 4.0, z * 0.35)), 0.5, 0.75)
    color = n.shade(color, 1.0 - runs * 0.45)
    return Look(n, color, 0.88, 0.0, mortar * -0.006 + n.noise(22.0, 4.0, 0.7, at=n.place) * 0.003, round=0.01)
