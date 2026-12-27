from math import cos, pi, sin

import shapes
from looks import BONE, CHARCOAL, INK, ORANGE, material
from mathutils import Matrix
from shapes import arc, box, curved, cylinder, disc, lathe, loft, on_plane, panel, pipe, prism, side, trim, turned

ARCH = 0.445
AXLE = 1.25
HUB = 0.38
WHEEL = 0.36
RIGHT = (90.0, 0.0, 90.0)
LEFT = (90.0, 0.0, -90.0)
FRONT = (90.0, 0.0, 180.0)
REAR = (90.0, 0.0, 0.0)
AHEAD = (-90.0, 0.0, 0.0)

STATIONS = [
    (1.98, 0.71, 0.46, 0.64, 0.76, 0.79),
    (1.90, 0.81, 0.38, 0.64, 0.79, 0.835),
    (1.70, 0.855, 0.34, 0.65, 0.82, 0.865),
    (0.80, 0.875, 0.30, 0.67, 0.875, 0.93),
    (-0.60, 0.88, 0.30, 0.67, 0.885, 0.94),
    (-1.60, 0.865, 0.34, 0.67, 0.885, 0.94),
    (-1.88, 0.82, 0.42, 0.67, 0.875, 0.93),
    (-1.95, 0.755, 0.50, 0.67, 0.86, 0.90),
]

LOW = {"front": 0.78, "rear": -1.62, "half": 0.775, "z": 0.915}
HIGH = {"front": 0.10, "rear": -1.30, "half": 0.60, "z": 1.41}


def corner(level, x, y):
    return (level["half"] * x, level[y], level["z"])


def windscreen():
    return [corner(LOW, 1, "front"), corner(LOW, -1, "front"), corner(HIGH, -1, "front"), corner(HIGH, 1, "front")]


def back_window():
    return [corner(LOW, -1, "rear"), corner(LOW, 1, "rear"), corner(HIGH, 1, "rear"), corner(HIGH, -1, "rear")]


def flank():
    return [corner(LOW, 1, "rear"), corner(LOW, 1, "front"), corner(HIGH, 1, "front"), corner(HIGH, 1, "rear")]


def flipped(corners):
    a, b, c, d = [(-x, y, z) for x, y, z in corners]
    return [b, a, d, c]


def shell(m, looks):
    rings = []
    for y, w, zb, zm, zh, zt in STATIONS:
        right = [(w * 0.78, y, zb), (w * 0.965, y, zb + 0.07), (w, y, zm), (w * 0.985, y, zh), (w * 0.93, y, zt), (w * 0.45, y, zt + 0.018)]
        rings.append(right + [(-x, a, b) for x, a, b in reversed(right)])
    dark = looks["dark"]
    cuts = []
    for s in (-1, 1):
        for y in (AXLE, -AXLE):
            cuts.append((shapes.moved(cylinder(ARCH, 0.66, 72), (s * 0.90, y, HUB), (0, 90, 0)), dark))
        for y in (0.665, -0.42):
            cuts.append((shapes.moved(box((0.07, 0.007, 0.52)), (s * 0.885, y, 0.665)), dark))
        cuts.append((shapes.moved(box((0.074, 1.10, 0.007)), (s * 0.885, 0.1225, 0.4115)), dark))
        cuts.append((shapes.moved(box((0.007, 0.96, 0.06)), (s * 0.715, 1.30, 0.925), (-4.2, 0, 0)), dark))
        cuts.append((shapes.moved(box((0.21, 0.30, 0.10)), (s * 0.30, 1.36, 0.93), (-4.2, 0, 0)), dark))
        cuts.append((shapes.moved(box((0.30, 0.09, 0.145)), (s * 0.545, -1.945, 0.77)), dark))
        cuts.append((shapes.moved(box((0.06, 0.15, 0.05)), (s * 0.89, -0.27, 0.80)), dark))
    cuts.append((shapes.moved(box((1.43, 0.007, 0.06)), (0, 0.825, 0.945)), dark))
    cuts.append((shapes.moved(box((1.36, 0.14, 0.205)), (0, 1.955, 0.668)), dark))
    cuts.append((shapes.moved(box((1.20, 0.05, 0.007)), (0, -1.945, 0.60)), dark))
    return m.add(loft(rings), looks["body"], bevel=0.022, steps=3, cuts=cuts)


def cabin(m, looks):
    ring = lambda level: [corner(level, 1, "front"), corner(level, 1, "rear"), corner(level, -1, "rear"), corner(level, -1, "front")]
    dark, glass = looks["dark"], looks["glass"]
    openings = [
        (windscreen(), [(0.055, 0.08), (0.945, 0.08), (0.93, 0.90), (0.07, 0.90)], 0.03),
        (back_window(), [(0.09, 0.20), (0.91, 0.20), (0.90, 0.84), (0.10, 0.84)], 0.05),
    ]
    for corners in (flank(), flipped(flank())):
        turn = (lambda u: u) if corners[0][0] > 0 else (lambda u: 1 - u)
        for outline in ([(0.515, 0.11), (0.90, 0.11), (0.885, 0.85), (0.515, 0.85)], [(0.10, 0.11), (0.47, 0.11), (0.47, 0.85), (0.125, 0.85)]):
            points = [(turn(u), v) for u, v in outline]
            openings.append((corners, points if turn(0) == 0 else points[::-1], 0.05))
    cuts, panes = [], []
    for corners, outline, cut in openings:
        outline = trim(outline, cut)
        cuts.append((panel(corners, outline, -0.022, 0.08), dark))
        panes.append(panel(corners, outline, -0.05, -0.010))
    m.add(loft([ring(LOW), ring(HIGH), [(x * 0.72, y * 0.8 - 0.1, 1.432) for x, y, _ in ring(HIGH)]]), looks["body"], bevel=0.03, steps=4, cuts=cuts)
    for pane in panes:
        m.add(pane, glass)
    banner = windscreen()
    m.add(panel(banner, [(0.075, 0.735), (0.925, 0.735), (0.915, 0.885), (0.085, 0.885)], -0.0098, -0.0085), looks["second"])
    spot = on_plane(banner, 0.5, 0.81, -0.0072)
    ahead = Matrix.Translation(spot) @ plane_turn(banner)
    m.print("BITEY", looks["ink"], 0.055, (0, 0, 0), (0, 0, 0), base=ahead)


def plane_turn(corners):
    a, b, c, d = [shapes.Vector(point) for point in corners]
    across = (b - a).normalized()
    up = (d + c - a - b)
    up = (up - across * up.dot(across)).normalized()
    out = across.cross(up)
    return Matrix((across, up, out)).transposed().to_4x4()


def face(m, looks):
    dark, chrome = looks["dark"], looks["metal"]
    for k in range(4):
        m.add(box((1.34, 0.02, 0.012)), looks["plastic"], (0, 1.915, 0.60 + k * 0.045), bevel=0.003)
    for x, r in ((0.535, 0.092), (0.325, 0.076)):
        for s in (-1, 1):
            at = (s * x, 1.93, 0.668)
            m.add(lathe([(0.0, -0.05), (r * 0.6, -0.045), (r * 0.98, 0.012), (r * 1.08, 0.02), (r * 1.1, 0.0), (r * 1.02, -0.05)], 48), chrome, at, AHEAD)
            m.add(lathe([(r * 0.96, 0.0), (r * 0.94, 0.012), (r * 0.7, 0.026), (r * 0.35, 0.034), (0.0, 0.037)], 48), looks["lamp"], at, AHEAD)
    m.add(prism(trim([(-0.075, -0.045), (0.075, -0.045), (0.075, 0.045), (-0.075, 0.045)], 0.02), 0.016), looks["second"], (0, 1.93, 0.668), FRONT, bevel=0.004)
    m.print("B", looks["ink"], 0.055, (0, 1.9395, 0.667), FRONT)

    outline = [(-0.90, 1.735), (0.90, 1.735), (0.90, 1.90), (0.70, 2.10), (-0.70, 2.10), (-0.90, 1.90)]
    cuts = [(shapes.moved(box((0.74, 0.2, 0.10)), (0, 2.10, 0.405)), dark)]
    cuts += [(shapes.moved(cylinder(0.052, 0.12, 32), (s * 0.57, 2.09, 0.43), AHEAD), dark) for s in (-1, 1)]
    cuts += [(shapes.moved(box((0.8, 0.7, 0.012)), (s * 0.95, 1.95, 0.50)), dark) for s in (-1, 1)]
    m.add(shapes.moved(prism(outline, 0.255), (0, 0, 0.428)), looks["plastic"], bevel=0.028, steps=3, cuts=cuts)
    for s in (-1, 1):
        m.add(lathe([(0.046, 0.0), (0.044, 0.01), (0.02, 0.02), (0.0, 0.022)], 32), looks["lamp"], (s * 0.57, 2.05, 0.43), AHEAD)
        m.add(box((0.15, 0.03, 0.045)), looks["amber"], (s * 0.805, 2.003, 0.525), (0, 0, -s * 45), bevel=0.006)
        m.add(pipe(curved([(s * 0.30, 2.06, 0.33), (s * 0.30, 2.15, 0.33), (s * 0.22, 2.15, 0.33)], 0.03), 0.013), looks["hook"])
    for k in range(3):
        m.add(box((0.72, 0.012, 0.010)), looks["plastic"], (0, 2.045, 0.378 + k * 0.027), bevel=0.002)
    m.add(side([(1.55, 0.235), (2.03, 0.305), (2.06, 0.30), (2.05, 0.285), (1.56, 0.215)], 0.78), looks["metal"], bevel=0.005)
    for k in range(5):
        m.add(box((0.05, 0.30, 0.008)), looks["metal"], (-0.28 + k * 0.14, 1.83, 0.268), (8.3, 0, 0), bevel=0.003)


def back(m, looks):
    outline = [(-0.89, -1.735), (-0.89, -1.88), (-0.72, -2.06), (0.72, -2.06), (0.89, -1.88), (0.89, -1.735)]
    cuts = [(shapes.moved(box((0.46, 0.09, 0.15)), (0, -2.05, 0.49)), looks["dark"])]
    cuts += [(shapes.moved(box((0.8, 0.7, 0.012)), (s * 0.95, -1.92, 0.50)), looks["dark"]) for s in (-1, 1)]
    m.add(shapes.moved(prism(outline, 0.25), (0, 0, 0.45)), looks["plastic"], bevel=0.028, steps=3, cuts=cuts)
    m.add(box((0.40, 0.012, 0.105)), looks["paper"], (0, -2.012, 0.49), bevel=0.004)
    m.print("BITEY 07", looks["ink"], 0.05, (0, -2.0195, 0.49), REAR)
    for s in (-1, 1):
        m.add(box((0.275, 0.05, 0.12)), looks["tail"], (s * 0.545, -1.938, 0.77), bevel=0.012, steps=3)
        m.add(box((0.055, 0.056, 0.122)), looks["amber"], (s * 0.645, -1.938, 0.77), bevel=0.008)
        m.add(box((0.006, 0.058, 0.124)), looks["dark"], (s * 0.612, -1.938, 0.77))
    m.print("BITEY", looks["ink"], 0.085, (0, -1.9545, 0.745), REAR)
    for x in (0.42, 0.53):
        m.add(lathe([(0.028, -0.16), (0.036, -0.16), (0.038, 0.06), (0.034, 0.065), (0.030, 0.06), (0.028, -0.10), (0.0, -0.10)], 28), looks["metal"], (x, -2.05, 0.30), (90, 0, 0))
    m.add(side([(-1.22, 1.385), (-1.60, 1.475), (-1.665, 1.485), (-1.665, 1.462), (-1.58, 1.435), (-1.24, 1.345)], 1.10), looks["plastic"], bevel=0.01, steps=3)
    for s in (-1, 1):
        m.add(side(trim([(-1.40, 1.36), (-1.44, 1.45), (-1.70, 1.52), (-1.70, 1.42), (-1.60, 1.38)], 0.02), 0.018), looks["body"], (s * 0.555, 0, 0), bevel=0.004)
    m.add(pipe([(0.10, -1.60, 0.99), (-0.20, -1.545, 1.08)], 0.007), looks["dark"])
    m.add(box((0.50, 0.012, 0.016)), looks["dark"], (-0.05, -1.555, 1.075), (0, 11, 0), bevel=0.003)


def sides(m, looks, body):
    for s in (-1, 1):
        for y in (AXLE, -AXLE):
            m.add(arc(ARCH - 0.004, ARCH + 0.082, 0.15, -14, 194, 40), looks["plastic"], (s * 0.862, y, HUB), bevel=0.018, steps=3)
            for k in range(7):
                a = pi * (k + 0.5) / 7
                r = ARCH + 0.042
                m.add(cylinder(0.011, 0.012, 12), looks["metal"], (s * 0.938, y + cos(a) * r, HUB + sin(a) * r), (0, 90, 0), bevel=0.003)
        m.add(box((0.11, 1.44, 0.115)), looks["plastic"], (s * 0.862, 0, 0.325), bevel=0.02, steps=3)
        for y in (AXLE - 0.52, -AXLE - 0.505):
            m.add(box((0.25, 0.010, 0.27)), looks["flap"], (s * 0.80, y, 0.265), bevel=0.004)
        m.add(box((0.026, 0.13, 0.026)), looks["dark"], (s * 0.884, -0.27, 0.808), bevel=0.008, steps=3)
        m.add(pipe(curved([(s * 0.80, 0.56, 0.93), (s * 0.90, 0.55, 0.965), (s * 0.93, 0.55, 1.0)], 0.02), 0.016), looks["plastic"])
        m.add(box((0.185, 0.10, 0.125)), looks["body"], (s * 0.955, 0.55, 1.035), (0, 0, -s * 8), bevel=0.026, steps=4)
        m.add(box((0.155, 0.006, 0.098)), looks["glass"], (s * 0.952, 0.4985, 1.035), (0, 0, -s * 8), bevel=0.002)
        turn = RIGHT if s > 0 else LEFT
        m.add(disc(0.178), looks["ink"], (s * 0.93, 0.135, 0.655), turn, wrap=(body, 0.0016))
        m.add(disc(0.168), looks["second"], (s * 0.93, 0.135, 0.655), turn, wrap=(body, 0.0026))
        m.print("07", looks["ink"], 0.185, (s * 0.93, 0.135, 0.653), turn, wrap=(body, 0.0038))
        m.print("BITEY", looks["second"], 0.075, (s * 0.93, -0.575, 0.815), turn, wrap=(body, 0.002))
        for k in range(5):
            m.add(box((0.205, 0.012, 0.03)), looks["plastic"], (s * 0.30, 1.245 + k * 0.057, 0.892 - k * 0.0042), (38, 0, 0), bevel=0.002)
        m.add(cylinder(0.016, 0.012, 16), looks["metal"], (s * 0.60, 1.74, 0.876), (-6, 0, 0), bevel=0.003)
    m.add(lathe([(0.0, 0.0), (0.075, 0.0), (0.078, 0.006), (0.07, 0.012), (0.0, 0.012)], 32), looks["dark"], (0.868, -1.42, 0.80), (0, 86, 0))


def top(m, looks):
    z = 1.515
    m.add(pipe(curved([(-0.55, 0.02, 1.40), (-0.55, 0.03, z), (0.55, 0.03, z), (0.55, 0.02, 1.40)], 0.05), 0.017), looks["plastic"])
    for x in (-0.405, -0.135, 0.135, 0.405):
        at = (x, 0.06, z + 0.01)
        m.add(lathe([(0.0, -0.085), (0.045, -0.08), (0.085, -0.03), (0.098, 0.028), (0.098, 0.04), (0.090, 0.04), (0.086, 0.02)], 40), looks["plastic"], at, AHEAD)
        m.add(lathe([(0.089, 0.018), (0.087, 0.03), (0.06, 0.042), (0.03, 0.047), (0.0, 0.049)], 40), looks["lamp"], at, AHEAD)
        m.add(box((0.03, 0.05, 0.04)), looks["plastic"], (x, 0.03, z - 0.095), bevel=0.005)
    m.add(side([(-0.20, 1.425), (-0.24, 1.492), (-0.30, 1.497), (-0.66, 1.425)], 0.30), looks["body"], bevel=0.012, steps=3)
    m.add(box((0.25, 0.03, 0.036)), looks["dark"], (0, -0.215, 1.459), (12, 0, 0), bevel=0.004)
    m.add(pipe([(-0.42, -1.05, 1.42), (-0.42, -1.22, 1.80)], 0.0035, 6), looks["dark"])
    m.add(cylinder(0.018, 0.03, 16), looks["dark"], (-0.42, -1.05, 1.428), bevel=0.004)
    m.print("07", looks["ink"], 0.30, (0, -0.94, 1.4345), (0, 0, 0))


def car(m):
    looks = {
        "body": material("body", ORANGE, BONE),
        "dark": material("plastic", "111315", 0.7, 0.25),
        "plastic": material("plastic", CHARCOAL, 0.6, 0.6),
        "metal": material("metal"),
        "glass": material("glass"),
        "second": material("ink", BONE, 0.25, 0.4),
        "ink": material("ink", INK, 0.2),
        "paper": material("paper"),
        "lamp": material("lamp"),
        "amber": material("ink", "D2700A", 0.0, 0.14),
        "tail": material("tail"),
        "hook": material("ink", "B3261A", 0.3),
        "flap": material("plastic", "9E2418", 0.7, 0.9),
    }
    body = shell(m, looks)
    cabin(m, looks)
    face(m, looks)
    back(m, looks)
    sides(m, looks, body)
    top(m, looks)


def tire(m, rubber, white=None, *, base=None):
    across = turned((0, 0, 0), (0, 90, 0))
    base = (base or Matrix.Identity(4)) @ across
    profile = [(0.205, -0.088), (0.225, -0.108), (0.262, -0.120), (0.305, -0.122), (0.332, -0.112), (0.347, -0.088), (0.347, 0.088), (0.332, 0.112), (0.305, 0.122), (0.262, 0.120), (0.225, 0.108), (0.205, 0.088)]
    m.add(lathe(profile + [profile[0]], 96, caps=False), rubber, base=base, smooth=50)
    count = 36
    for k in range(count):
        a = 360.0 * k / count
        turn = Matrix.Rotation(a * pi / 180.0, 4, "Z")
        for row, (height, skew, shift) in enumerate(((-0.026, 24, 0.0), (0.026, -24, 0.5))):
            step = Matrix.Rotation(2 * pi * shift / count, 4, "Z")
            m.add(box((0.026, 0.040, 0.044)), rubber, (0.3475, 0, height), (skew, 0, 0), bevel=0.004, steps=1, base=base @ turn @ step)
        for s in (-1, 1):
            step = Matrix.Rotation(pi * (0.5 if s > 0 else 0.0) / count, 4, "Z")
            m.add(box((0.03, 0.038, 0.052)), rubber, (0.3425, 0, s * 0.083), (0, s * 16, 0), bevel=0.005, steps=1, base=base @ turn @ step)
    if white is None:
        return
    for word, middle in (("BITEY", 90.0), ("RALLY", 270.0)):
        for k, letter in enumerate(word):
            a = middle - (k - (len(word) - 1) / 2) * 13.0
            turn = Matrix.Rotation(a * pi / 180.0, 4, "Z")
            m.add(shapes.letters(letter, 0.042, 0.002), white, (0.274, 0, 0.1222), (0, 0, -90), base=base @ turn)


def wheel(m):
    rubber, rim, metal, dark = material("rubber"), material("paint", BONE, 0.42, 0.4, 0.9), material("metal"), material("plastic", "111315", 0.7, 0.3)
    tire(m, rubber, material("ink", BONE, 0.5))
    base = turned((0, 0, 0), (0, 90, 0))
    lip = [(0.196, -0.095), (0.216, -0.095), (0.216, 0.086), (0.222, 0.100), (0.212, 0.108), (0.200, 0.098), (0.194, 0.075), (0.190, 0.02), (0.196, -0.095)]
    m.add(lathe(lip, 72, caps=False), rim, base=base)
    m.add(cylinder(0.185, 0.012, 48), dark, (0, 0, -0.075), base=base)
    m.add(cylinder(0.150, 0.022, 48), metal, (0, 0, -0.02), bevel=0.003, base=base)
    for k in range(8):
        turn = Matrix.Rotation(2 * pi * k / 8, 4, "Z")
        spoke = loft([[(0.04, -0.028, 0.03), (0.04, 0.028, 0.03), (0.04, 0.028, 0.062), (0.04, -0.028, 0.062)], [(0.198, -0.020, 0.052), (0.198, 0.020, 0.052), (0.198, 0.020, 0.084), (0.198, -0.020, 0.084)]])
        m.add(spoke, rim, bevel=0.007, steps=3, base=base @ turn)
    m.add(lathe([(0.0, 0.02), (0.070, 0.02), (0.070, 0.066), (0.060, 0.074), (0.034, 0.074), (0.0, 0.074)], 40), rim, base=base)
    m.add(lathe([(0.030, 0.07), (0.030, 0.090), (0.024, 0.096), (0.0, 0.097)], 32), material("ink", ORANGE, 0.2, 0.35), base=base)
    for k in range(5):
        a = 2 * pi * k / 5
        m.add(cylinder(0.0085, 0.022, 6), metal, (cos(a) * 0.048, sin(a) * 0.048, 0.08), bevel=0.002, base=base)
    for k in range(20):
        a = 2 * pi * k / 20
        m.add(cylinder(0.005, 0.01, 8), metal, (cos(a) * 0.207, sin(a) * 0.207, 0.105), base=base)
