from math import cos, pi, sin

import shapes
from car import FRONT, LEFT, REAR, RIGHT
from looks import BONE, CHARCOAL, INK, ORANGE, SLATE, TEAL, YELLOW, material
from mathutils import Matrix
from shapes import box, curved, cylinder, lathe, loft, pipe, prism, side, trim

SLAB = 3.0
SLABS = {
    "slab_plain": (1.0, 0.0, 0.6, 0, False),
    "slab_worn": (2.0, 0.0, 1.0, 1, False),
    "slab_tracks": (3.0, 0.35, 0.5, 3, False),
    "slab_puddle": (4.0, 1.0, 0.8, 1, False),
    "slab_wet": (5.0, 1.5, 0.5, 0, False),
    "slab_line": (6.0, 0.0, 0.8, 1, True),
}


def slab(m, name):
    seed, puddles, cracks, marks, line = SLABS[name]
    part = shapes.bmesh.new()
    shapes.bmesh.ops.create_grid(part, x_segments=1, y_segments=1, size=SLAB)
    m.add(part, material("slab", SLAB, seed, puddles, cracks, marks, line))


def waves(start, end, pitch, depth):
    out, x = [], start
    count = round((end - start) / pitch)
    pitch = (end - start) / count
    for k in range(count):
        a = start + k * pitch
        out += [(a, 0.0), (a + pitch * 0.30, 0.0), (a + pitch * 0.45, -depth), (a + pitch * 0.85, -depth)]
    return out + [(end, 0.0)]


def sheet(points, height, thick=0.02):
    line = [(x, y) for x, y in points]
    outline = line + [(line[-1][0], -0.12), (line[0][0], -0.12)]
    return prism(outline, height)


def container(m, code, number, words="BITEY"):
    long, wide, high = 6.06, 2.44, 2.59
    skin = material("paint", code, 0.34, 0.45, 0.8, 0.0, 0.6, 0.55, 0.016)
    frame = material("paint", code, 0.45, 0.45, 0.9, 0.0, 0.6, 0.6, 0.018)
    steel, dark = material("metal", "85898B", 0.45, 0.4), material("plastic", "151617", 0.75, 0.0)
    bone = material("ink", CHARCOAL if words == "FREIGHT" else BONE, 0.6)
    x, y, z = wide / 2, long / 2, high
    m.add(box((wide - 0.25, long - 0.25, high - 0.2)), dark, (0, 0, high / 2))
    wall = waves(-y + 0.15, y - 0.15, 0.278, 0.036)
    walls = {}
    for s in (-1, 1):
        turn = Matrix.Rotation(-s * pi / 2, 4, "Z")
        walls[s] = m.add(sheet(wall, high - 0.26), skin, (0, x - 0.02, high / 2 + 0.01), base=turn, smooth=20)
    m.add(sheet(waves(-x + 0.13, x - 0.13, 0.25, 0.036), high - 0.26), skin, (0, y - 0.02, high / 2 + 0.01), smooth=20)
    top = sheet(waves(-y + 0.1, y - 0.1, 0.30, 0.02), wide - 0.2)
    m.add(top, skin, (0, 0, high - 0.012), base=Matrix.Translation((0, 0, high - 0.012)) @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ Matrix.Translation((0, 0, -(high - 0.012))), smooth=20)
    for a in (-1, 1):
        for b in (-1, 1):
            m.add(box((0.15, 0.15, high - 0.2)), frame, (a * (x - 0.075), b * (y - 0.075), high / 2), bevel=0.012)
            for c in (0.059, high - 0.059):
                cuts = [(shapes.moved(cylinder(0.035, 0.1, 20), (a * x, b * (y - 0.09), c), (0, 90, 0)), dark), (shapes.moved(cylinder(0.035, 0.1, 20), (a * (x - 0.082), b * y, c), (90, 0, 0)), dark)]
                m.add(shapes.moved(box((0.164, 0.18, 0.118)), (a * (x - 0.082), b * (y - 0.09), c)), frame, bevel=0.008, cuts=cuts)
        m.add(box((0.10, long - 0.3, 0.13)), frame, (a * (x - 0.05), 0, 0.075), bevel=0.01)
        m.add(box((0.08, long - 0.3, 0.09)), frame, (a * (x - 0.04), 0, high - 0.055), bevel=0.01)
        m.add(box((wide - 0.3, 0.10, 0.13)), frame, (0, a * (y - 0.05), 0.075), bevel=0.01)
        m.add(box((wide - 0.3, 0.08, 0.11)), frame, (0, a * (y - 0.04), high - 0.06), bevel=0.01)
        door = [(shapes.moved(box((0.82, 0.04, 0.52)), (a * 0.525, -y + 0.045, 0.44 + k * 0.60)), skin) for k in range(4)]
        m.add(shapes.moved(box((1.045, 0.05, high - 0.27)), (a * 0.53, -y + 0.07, high / 2)), skin, bevel=0.008, cuts=door)
        for bar in (0.27, 0.80):
            m.add(cylinder(0.017, high - 0.22, 14), steel, (a * bar, -y + 0.015, high / 2))
            for c in (0.17, 0.75, 1.3, 1.85, high - 0.17):
                m.add(box((0.085, 0.035, 0.05)), steel, (a * bar, -y + 0.02, c), bevel=0.006)
            m.add(box((0.32, 0.016, 0.035)), steel, (a * (bar - 0.13 if bar > 0.5 else bar + 0.13), -y - 0.004, 1.10), (0, a * 4, 0), bevel=0.005)
        for c in (0.35, 0.95, 1.6, 2.2):
            m.add(cylinder(0.02, 0.13, 12), steel, (a * (x - 0.115), -y + 0.02, c))
    m.add(box((0.02, 0.03, high - 0.3)), dark, (0, -y + 0.05, high / 2))
    m.print("BITEY", bone, 0.19, (0.535, -y + 0.0215, 2.25), REAR)
    m.print(number, bone, 0.085, (0.535, -y + 0.0215, 2.06), REAR)
    for s in (-1, 1):
        turn = RIGHT if s > 0 else LEFT
        if s > 0 and words:
            m.stencil(words, bone, 1.25 if len(words) < 6 else 0.92, (s * (x - 0.05), 0, 1.30), turn, walls[s])
        m.add(box((0.024, 1.36, 0.22)), frame, (s * (x - 0.022), s * 2.05, 2.22), bevel=0.004)
        m.print(number, bone, 0.13, (s * (x - 0.0085), s * 2.05, 2.22), turn)


def container_teal(m):
    container(m, TEAL, "BTY 407 113 2")


def container_rust(m):
    container(m, "8C3A22", "BTY 220 951 7")


def container_bone(m):
    container(m, "A9A493", "BTY 618 034 0", "FREIGHT")


def container_blue(m):
    container(m, "27496B", "BTY 075 577 4", "")


def mast(m):
    steel, base, dark = material("metal", "8A8F92", 0.42, 0.3), material("concrete"), material("plastic", CHARCOAL, 0.55, 0.0)
    m.add(prism(trim([(-0.45, -0.45), (0.45, -0.45), (0.45, 0.45), (-0.45, 0.45)], 0.1), 0.9), base, (0, 0, 0.45), bevel=0.03, steps=3)
    m.add(prism(trim([(-0.27, -0.27), (0.27, -0.27), (0.27, 0.27), (-0.27, 0.27)], 0.05), 0.04), steel, (0, 0, 0.92), bevel=0.006)
    m.add(lathe([(0.15, 0.92), (0.145, 2.0), (0.10, 9.2), (0.0, 9.2)], 24, caps=False), steel, smooth=50)
    for a in (-1, 1):
        for b in (-1, 1):
            m.add(cylinder(0.018, 0.08, 10), steel, (a * 0.21, b * 0.21, 0.96))
    m.add(box((2.5, 0.12, 0.12)), steel, (0, 0, 9.1), bevel=0.01)
    for k in range(4):
        x = -0.99 + k * 0.66
        turn = Matrix.Translation((x, 0.22, 9.02)) @ Matrix.Rotation(-0.62, 4, "X")
        m.add(box((0.50, 0.17, 0.42)), dark, bevel=0.03, steps=3, base=turn)
        m.add(box((0.43, 0.02, 0.35)), material("lamp", "FFE3B8", 1.0, 16.0), (0, 0.085, 0), bevel=0.006, base=turn)
        for f in range(6):
            m.add(box((0.40, 0.05, 0.012)), dark, (0, -0.10, -0.15 + f * 0.06), base=turn)
        m.add(box((0.05, 0.22, 0.05)), steel, (x, 0.08, 9.06), bevel=0.006)


def hall(m):
    skin, frame, wall = material("paint", "68777A", 0.25, 0.55, 0.7, 0.0, 0.6, 0.55, 0.02), material("paint", CHARCOAL, 0.3, 0.5, 0.7, 0.0, 0.6, 0.3, 0.02), material("brick")
    dark, door = material("plastic", "14171A", 0.7, 0.0), material("paint", ORANGE, 0.42, 0.45, 0.8, 0.0, 0.6, 0.4, 0.02)
    long, high, deep = 36.0, 9.0, 8.0
    openings = [(-9.0, 4.6), (3.0, 4.6), (15.0, 4.6)]
    cuts = [(shapes.moved(box((wide, 1.0, 9.2)), (x, 0, 0)), dark) for x, wide in openings]
    m.add(shapes.moved(box((long, 0.5, 3.2)), (0, 0.25, 1.6)), wall, cuts=cuts)
    front = prism([(a, b) for a, b in waves(-long / 2, long / 2, 0.40, 0.05)] + [(long / 2, -0.4), (-long / 2, -0.4)], high - 3.2)
    shapes.bmesh.ops.transform(front, matrix=Matrix.Diagonal((1, -1, 1, 1)), verts=front.verts)
    shapes.bmesh.ops.reverse_faces(front, faces=front.faces)
    lights = [(shapes.moved(box((4.2, 1.6, 1.1)), (-15 + k * 6.0, 0, 6.9)), dark) for k in range(6)]
    lights += [(shapes.moved(box((wide + 0.3, 1.6, 1.8)), (x, 0, 3.7)), dark) for x, wide in openings]
    m.add(front, skin, (0, 0.05, 3.2 + (high - 3.2) / 2), cuts=lights, smooth=20)
    m.add(box((long, deep, 0.3)), frame, (0, deep / 2 - 0.3, high + 0.1), bevel=0.03)
    m.add(box((long, deep - 0.8, high)), dark, (0, deep / 2 + 0.4, high / 2))
    for k in range(7):
        m.add(box((0.35, 0.35, high)), frame, (-18 + k * 6.0, -0.12, high / 2), bevel=0.02)
    for x, wide in openings:
        for r in range(22):
            m.add(box((wide - 0.1, 0.05, 0.185)), door, (x, 0.18, 0.1 + r * 0.2), bevel=0.02, steps=1)
        for s in (-1, 1):
            m.add(box((0.25, 0.5, 4.6)), material("stripes", YELLOW, INK, 0.3), (x + s * (wide / 2 + 0.05), -0.1, 2.3), bevel=0.02)
        m.add(box((wide + 0.6, 0.6, 0.35)), frame, (x, -0.1, 4.65), bevel=0.03)
        m.add(box((1.3, 0.35, 0.10)), material("lamp", "FFD9A0", 1.0, 3.0), (x, -0.42, 4.95), bevel=0.02)
        m.add(box((1.4, 0.42, 0.06)), frame, (x, -0.42, 5.03), bevel=0.01)
        m.print(str(1 + openings.index((x, wide))), material("ink", BONE, 0.5), 1.5, (x, 0.153, 2.2), REAR)
    glow = material("lamp", "FFC98A", 0.35, 1.5)
    for k in range(6):
        for c in range(5):
            m.add(box((0.80, 0.03, 1.06)), glow if (k * 7 + c * 3) % 11 < 4 else material("glass"), (-15 + k * 6.0 - 1.68 + c * 0.84, 0.14, 6.9))
        for c in range(6):
            m.add(box((0.05, 0.08, 1.12)), frame, (-15 + k * 6.0 - 2.1 + c * 0.84, 0.10, 6.9))
        m.add(box((4.3, 0.12, 0.08)), frame, (-15 + k * 6.0, 0.02, 6.33), bevel=0.01)
        m.add(box((4.3, 0.12, 0.08)), frame, (-15 + k * 6.0, 0.02, 7.47), bevel=0.01)
    for x in (-17.4, -5.4, 6.6):
        m.add(pipe(curved([(x, -0.35, high), (x, -0.35, 0.4), (x, -0.6, 0.15)], 0.2), 0.075), frame)


def crane(m):
    skin, frame, dark = material("paint", ORANGE, 0.3, 0.5, 0.7, 0.0, 0.6, 0.35, 0.03), material("paint", SLATE, 0.3, 0.5, 0.7, 0.0, 0.6, 0.35, 0.03), material("plastic", CHARCOAL, 0.6, 0.0)
    for x in (-8.0, 8.0):
        for y in (-5.0, 5.0):
            m.add(loft([[(x + a, y * 1.15 + b, 1.0) for a, b in ((-0.6, -0.6), (0.6, -0.6), (0.6, 0.6), (-0.6, 0.6))], [(x + a, y * 0.75 + b, 22.0) for a, b in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5))]]), skin, bevel=0.06)
            m.add(box((1.5, 2.6, 1.0)), dark, (x, y * 1.15, 0.6), bevel=0.1)
        m.add(box((0.9, 11.6, 0.9)), skin, (x, 0, 3.2), bevel=0.06)
        m.add(box((0.8, 9.0, 0.9)), skin, (x, 0, 13.0), bevel=0.06)
        m.add(pipe([(x, -5.4, 3.6), (x, 4.2, 13.0)], 0.22, 10), skin)
        m.add(pipe([(x, 4.2, 13.4), (x, -3.7, 21.6)], 0.22, 10), skin)
    for y in (-3.7, 3.7):
        m.add(box((46.0, 1.0, 1.7)), skin, (6.0, y, 22.6), bevel=0.08)
    for k in range(9):
        m.add(box((0.4, 7.4, 0.5)), skin, (-16 + k * 5.5, 0, 22.6), bevel=0.04)
    m.add(box((7.0, 5.0, 3.6)), frame, (-10.0, 0, 25.4), bevel=0.12)
    m.add(box((3.0, 8.4, 1.0)), dark, (15.0, 0, 24.0), bevel=0.08)
    m.add(box((2.2, 2.2, 2.4)), frame, (12.4, 0, 20.2), bevel=0.15)
    for s in (-1, 1):
        for y in (-1.0, 1.0):
            m.add(pipe([(15.0 + s * 0.9, y, 23.8), (15.0 + s * 0.9, y, 14.2)], 0.045, 6), dark)
    m.add(box((2.4, 6.1, 0.5)), material("paint", YELLOW, 0.4, 0.45, 0.7), (15.0, 0, 14.0), bevel=0.05)
    for s in (-1, 1):
        for x in (-8.0, 8.0):
            m.add(pipe([(x, s * 3.7, 23.4), (x, s * 0.4, 33.0)], 0.28, 10), skin)
    m.add(box((17.0, 1.2, 0.8)), skin, (0, 0, 33.0), bevel=0.06)
    for x, end in ((8.0, 28.0), (-8.0, -16.0)):
        for s in (-1, 1):
            m.add(pipe([(x, s * 0.5, 33.2), (end, s * 3.7, 23.4)], 0.12, 8), skin)
    m.print("BITEY", material("ink", BONE, 0.4), 1.25, (6.0, -4.205, 22.6), REAR)
    m.print("BITEY", material("ink", BONE, 0.4), 1.25, (6.0, 4.205, 22.6), FRONT)
