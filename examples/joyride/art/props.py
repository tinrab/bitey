from math import cos, pi, sin

import car
import shapes
from car import FRONT, LEFT, REAR, RIGHT
from looks import BONE, CHARCOAL, INK, ORANGE, SLATE, TEAL, YELLOW, material
from mathutils import Matrix
from shapes import arc, box, curved, cylinder, disc, lathe, loft, pipe, prism, side, trim, turned

UP = (0.0, 0.0, 0.0)
QUARTERS = [Matrix.Rotation(k * pi / 2, 4, "Z") for k in range(4)]


def crate(m):
    boards, dark, iron, ink = material("wood"), material("wood", "A87C48", "5F3E24", 0.45), material("metal", "50555A", 0.5, 0.25), material("ink", INK, 0.55, 0.8)
    m.add(box((0.92, 0.92, 0.92)), material("wood", "8E6A40", "4F3520"))
    for turn in [*QUARTERS, Matrix.Rotation(pi / 2, 4, "X"), Matrix.Rotation(-pi / 2, 4, "X")]:
        for k in range(5):
            m.add(box((0.178, 0.022, 0.93)), boards, (-0.372 + k * 0.186, -0.464 + m.rng.uniform(-0.002, 0.002), 0), bevel=0.004, base=turn)
    for turn in QUARTERS:
        for s in (-1, 1):
            m.add(box((1.0, 0.03, 0.115)), dark, (0, -0.485, s * 0.4425), bevel=0.006, base=turn)
            m.add(box((0.115, 0.028, 0.77)), dark, (s * 0.4125, -0.483, 0), bevel=0.006, base=turn)
            for z in (-1, 1):
                m.add(box((0.15, 0.008, 0.15)), iron, (s * 0.421, -0.4965, z * 0.421), bevel=0.002, base=turn)
                for a, b in ((-0.045, -0.045), (0.045, 0.045), (0.045, -0.045), (-0.045, 0.045)):
                    m.add(lathe([(0.0, 0.004), (0.006, 0.003), (0.009, 0.0)], 12, caps=False), iron, (s * 0.421 + a, -0.5, z * 0.421 + b), (90, 0, 0), base=turn)
        m.add(box((0.112, 0.024, 1.02)), dark, (0, -0.4815, 0), (0, 45, 0), bevel=0.005, base=turn)
    for z in (-1, 1):
        for x in (-1, 1):
            m.add(box((0.115, 0.77, 0.028)), dark, (x * 0.4425, 0, z * 0.483), bevel=0.006)
            m.add(box((0.77, 0.115, 0.028)), dark, (0, x * 0.4425, z * 0.4825), bevel=0.006)
        m.print("BITEY", ink, 0.13, (0, 0.04, z * 0.4765), (0, 0, 0) if z > 0 else (180, 0, 0))
        m.print("HANDLE WITH TEETH", ink, 0.045, (0, -0.10 * z, z * 0.4765), (0, 0, 0) if z > 0 else (180, 0, 0))


def carton(m):
    x, y, z = 0.60, 0.45, 0.42
    paper, tape, ink, label = material("card"), material("tape"), material("ink", "3B2A1B", 0.45, 0.85), material("paper")
    dark = material("card", "6B4A2A", 0.9)
    cuts = [(shapes.moved(box((0.004, y + 0.1, 0.006)), (0, 0, s * z / 2)), dark) for s in (-1, 1)]
    cuts += [(shapes.moved(box((0.0035, 0.008, z * 2)), (-x / 2 + 0.035, y / 2, 0)), dark)]
    m.add(box((x, y, z)), paper, bevel=0.007, steps=3, cuts=cuts)
    for s in (-1, 1):
        m.add(box((0.062, y + 0.0016, 0.0012)), tape, (0, 0, s * (z / 2 + 0.0004)))
        m.add(box((0.062, 0.0012, 0.095)), tape, (0, s * (y / 2 + 0.0004), z / 2 - 0.047))
        m.add(box((0.062, 0.0012, 0.095)), tape, (0, s * (y / 2 + 0.0004), -z / 2 + 0.047))
        turn = REAR if s < 0 else FRONT
        m.print("BITEY", ink, 0.075, (0, s * (y / 2 + 0.0006), 0.01), turn)
        for k in range(2):
            at = (s * (x / 2 + 0.0006), -0.13 + k * 0.075, 0.09)
            m.add(prism([(-0.024, 0.0), (0.0, 0.036), (0.024, 0.0), (0.009, 0.0), (0.009, -0.038), (-0.009, -0.038), (-0.009, 0.0)], 0.0008), ink, at, RIGHT if s > 0 else LEFT)
    m.add(box((0.15, 0.105, 0.0008)), label, (0.17, -0.09, z / 2 + 0.0008), (0, 0, 4))
    for k in range(15):
        m.add(box((m.rng.uniform(0.0015, 0.005), 0.038, 0.0006)), ink, (0.115 + k * 0.0078, -0.068 + k * 0.0005, z / 2 + 0.0016), (0, 0, 4))
    m.print("TO: YOU", ink, 0.016, (0.17, -0.118, z / 2 + 0.0016), (0, 0, 4))


def case(m):
    shell, dark, metal, bone = material("paint", SLATE, 0.36, 0.42, 0.7), material("plastic", CHARCOAL, 0.55, 0.3), material("metal"), material("ink", BONE, 0.45)
    pale = material("paint", ORANGE, 0.4, 0.4, 0.6)
    outline = trim([(-0.55, -0.38), (0.55, -0.38), (0.55, 0.38), (-0.55, 0.38)], 0.075)
    m.add(shapes.moved(prism(outline, 0.46), (0, 0, -0.13)), shell, bevel=0.018, steps=3)
    m.add(prism([(x * 0.975, y * 0.965) for x, y in outline], 0.10), dark, (0, 0, 0.11))
    m.add(shapes.moved(prism(outline, 0.21), (0, 0, 0.245)), shell, bevel=0.022, steps=3)
    m.add(prism(trim([(-0.38, -0.23), (0.38, -0.23), (0.38, 0.23), (-0.38, 0.23)], 0.06), 0.022), dark, (0, 0, 0.352), bevel=0.008, steps=3)
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-0.285, 0.265):
                m.add(prism(trim([(-0.075, -0.075), (0.075, -0.075), (0.075, 0.075), (-0.075, 0.075)], 0.045), 0.145), dark, (x * 0.485, y * 0.315, z), bevel=0.014, steps=3)
    for s in (-1, 1):
        for x in (-0.30, 0.0, 0.30):
            m.add(box((0.055, 0.018, 0.17)), dark, (x, s * 0.386, 0.11), bevel=0.006)
            m.add(box((0.034, 0.012, 0.075)), metal, (x, s * 0.396, 0.10), bevel=0.004)
        for x in (-0.36, 0.36):
            m.add(box((0.045, 0.018, 0.33)), shell, (x, s * 0.386, -0.15), bevel=0.007)
        turn = RIGHT if s > 0 else LEFT
        m.add(pipe(curved([(s * 0.55, -0.14, -0.02), (s * 0.595, -0.14, -0.02), (s * 0.595, 0.14, -0.02), (s * 0.55, 0.14, -0.02)], 0.03), 0.012), metal)
        for y in (-0.14, 0.14):
            m.add(box((0.018, 0.06, 0.06)), dark, (s * 0.553, y, -0.02), bevel=0.006)
        m.add(box((0.006, 0.40, 0.13)), pale, (s * 0.5505, 0, -0.22), bevel=0.002)
        m.print("07", material("ink", INK, 0.35), 0.095, (s * 0.5545, 0, -0.22), turn)
        m.print("BITEY FREIGHT", bone, 0.062, (0, s * 0.3812, -0.12), REAR if s < 0 else FRONT)
        m.print("KEEP UPRIGHT  /  40 KG", bone, 0.026, (0, s * 0.3812, -0.195), REAR if s < 0 else FRONT)


def barrel(m, code=TEAL, second=BONE):
    shell, lid = material("paint", code, 0.42, 0.4, 0.7, 0.0, 0.6, 0.22), material("paint", code, 0.55, 0.45, 0.9, 0.0, 0.6, 0.3)
    r, h = 0.285, 0.44
    half = [(r - 0.012, h - 0.002), (r + 0.006, h), (r + 0.009, h - 0.01), (r + 0.005, h - 0.02), (r, h - 0.026), (r, 0.30), (r, 0.172), (r + 0.004, 0.163), (r + 0.0105, 0.153), (r + 0.0105, 0.145), (r + 0.004, 0.135), (r, 0.126), (r, 0.02)]
    m.add(lathe(half + [(a, -b) for a, b in reversed(half)], 64, caps=False), shell, smooth=40)
    for s in (-1, 1):
        m.add(lathe([(0.0, h - 0.018), (r * 0.80, h - 0.018), (r * 0.83, h - 0.012), (r * 0.90, h - 0.012), (r * 0.93, h - 0.02), (r - 0.012, h - 0.02), (r - 0.011, h - 0.001)], 64, caps=False), lid, turn=(0 if s > 0 else 180, 0, 0), smooth=40)
    for x, a in ((0.17, 0.034), (-0.18, 0.022)):
        m.add(cylinder(a, 0.022, 24), material("metal", "8D9296", 0.4, 0.2), (x, 0.03, h - 0.012), bevel=0.004)
        m.add(box((a * 1.5, 0.008, 0.010)), material("metal"), (x, 0.03, h), bevel=0.002)
    band = lathe([(r + 0.0012, -0.075), (r + 0.0012, 0.075)], 64, caps=False)
    body = m.add(band, material("ink", second, 0.55, 0.5))
    for turn, angle in ((RIGHT, 1), (LEFT, -1)):
        m.print("BITEY 200 L", material("ink", INK, 0.45), 0.055, (angle * (r + 0.004), 0, 0.0), turn, wrap=(body, 0.0015))


def barrel_yellow(m):
    barrel(m, YELLOW, INK)


def cone(m):
    skin, bright, rubber = material("foam"), material("reflector"), material("plastic", "1B1C1E", 0.8, 0.5, 0.2)
    outline = trim([(-0.19, -0.19), (0.19, -0.19), (0.19, 0.19), (-0.19, 0.19)], 0.05)
    m.add(prism(outline, 0.035), rubber, (0, 0, 0.0175), bevel=0.008, steps=3)
    slope = lambda z: 0.135 - (z - 0.035) * (0.135 - 0.026) / (0.70 - 0.035)
    m.add(lathe([(0.155, 0.035), (0.150, 0.048), (slope(0.055), 0.056), (slope(0.69), 0.69), (0.024, 0.70), (0.018, 0.70), (0.016, 0.66), (0.0, 0.66)], 48, caps=False), skin, smooth=45)
    for low, high in ((0.27, 0.38), (0.48, 0.55)):
        m.add(lathe([(slope(low) + 0.0012, low), (slope(high) + 0.0012, high)], 48, caps=False), bright)


def pallet(m):
    light, dark = material("wood", "B58D5C", "6F4B2C", 0.6), material("wood", "A17A4C", "5A3C24", 0.7)
    nail = material("metal", "6B6B68", 0.5, 0.5)
    for y in (-0.35, 0.0, 0.35):
        m.add(box((1.2, 0.10, 0.022)), dark, (0, y, -0.061), bevel=0.003)
        for x in (-0.5275, 0.0, 0.5275):
            m.add(box((0.145, 0.10, 0.078)), dark, (x, y, -0.011), bevel=0.004)
    for x in (-0.5275, 0.0, 0.5275):
        m.add(box((0.145, 0.8, 0.022)), light, (x, 0, 0.039), bevel=0.003)
    for k, wide in enumerate((0.145, 0.10, 0.145, 0.10, 0.145)):
        y = -0.3275 + k * 0.16375
        m.add(box((1.2, wide, 0.022)), light, (m.rng.uniform(-0.002, 0.002), y, 0.061), bevel=0.003)
        for x in (-0.5275, 0.0, 0.5275):
            for s in (-1, 1):
                m.add(cylinder(0.005, 0.003, 8), nail, (x + s * 0.03, y + s * 0.02, 0.0722))


def loose_tire(m):
    car.tire(m, material("rubber", 0.8), base=turned((0, 0, 0), (0, -90, 0)))


def barrier(m):
    stone, band, iron = material("concrete"), material("stripes"), material("metal", "6A6E70", 0.5, 0.6)
    outline = [(-0.30, -0.40), (0.30, -0.40), (0.30, -0.32), (0.155, -0.10), (0.095, 0.40), (-0.095, 0.40), (-0.155, -0.10), (-0.30, -0.32)]
    part = prism(outline, 2.0)
    shapes.bmesh.ops.transform(part, matrix=Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), verts=part.verts)
    dark = material("concrete", "4A4640", 0.9)
    cuts = [(shapes.moved(box((0.34, 0.9, 0.09)), (s * 0.55, 0, -0.38)), dark) for s in (-1, 1)]
    m.add(part, stone, bevel=0.022, steps=3, cuts=cuts)
    for s in (-1, 1):
        corners = [(-s * 0.94, -s * 0.1492, -0.05), (s * 0.94, -s * 0.1492, -0.05), (s * 0.94, -s * 0.1024, 0.34), (-s * 0.94, -s * 0.1024, 0.34)]
        m.add(shapes.panel(corners, [(0, 0.42), (1, 0.42), (1, 0.9), (0, 0.9)], 0.0005, 0.004), band)
        for x in (-0.92, 0.92):
            m.add(pipe(curved([(x, 0.05 * s, 0.38), (x, 0.05 * s, 0.44), (x, -0.0 * s, 0.44)], 0.02), 0.011), iron)
    m.print("BITEY YARD", material("ink", INK, 0.7, 0.8), 0.075, (0, -0.1535, -0.06), (83.2, 0, 0))


def ramp(m):
    steel, frame, band = material("metal", "777C80", 0.45, 0.35), material("paint", TEAL, 0.5, 0.45, 0.8, 0.0, 0.6, 0.3), material("stripes")
    long, wide, high = 4.4, 3.0, 0.95
    m.add(loft([[(x, -long / 2, 0.0), (x, -long / 2, 0.018), (x, long / 2, high), (x, long / 2, high - 0.05)] for x in (-wide / 2, wide / 2)]), steel, bevel=0.003)
    angle = shapes.Vector((0, long, high - 0.018)).normalized()
    slope = 180 / pi * shapes.Vector((0, 1, 0)).angle(angle)
    for row in range(22):
        for column in range(16):
            y = -long / 2 + 0.15 + row * 0.19
            z = 0.018 + (y + long / 2) / long * (high - 0.018) + 0.001
            turn = 45 if (row + column) % 2 else -45
            m.add(box((0.10, 0.018, 0.007)), steel, (-1.40 + column * 0.1867, y, z), (slope, 0, 0), bevel=0.002, steps=1, base=Matrix.Translation((-1.40 + column * 0.1867, y, 0)) @ Matrix.Rotation(turn * pi / 180, 4, "Z") @ Matrix.Translation((1.40 - column * 0.1867, -y, 0)))
    for x in (-1, 0, 1):
        m.add(loft([[(x * 1.44 + a, -long / 2 + 0.25, 0.0), (x * 1.44 + a, -long / 2 + 0.25, 0.055), (x * 1.44 + a, long / 2 - 0.02, high - 0.05), (x * 1.44 + a, long / 2 - 0.02, 0.0)] for a in (-0.035, 0.035)]), frame, bevel=0.008)
    for s in (-1, 1):
        m.add(loft([[(s * 1.5 + a, -long / 2, 0.0), (s * 1.5 + a, -long / 2, 0.07), (s * 1.5 + a, long / 2, high + 0.055), (s * 1.5 + a, long / 2, high - 0.12)] for a in (-0.03, 0.03)]), band, bevel=0.008)
    m.add(box((wide, 0.06, 0.12)), frame, (0, long / 2 - 0.03, 0.06), bevel=0.01)
    m.add(box((wide, 0.05, 0.10)), band, (0, long / 2 + 0.005, high - 0.06), bevel=0.008)
    for s in (-1, 1):
        m.add(shapes.moved(box((0.06, 0.05, 1.62)), (s * 0.72, long / 2 - 0.05, high / 2 - 0.02), (0, s * 58, 0)), frame, bevel=0.008)
