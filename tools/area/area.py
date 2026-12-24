import struct
import sys
from pathlib import Path

import generated
import numpy as np

SIZE = 32
LOWEST = 0.045
SIDE = 40
TARGET = Path(__file__).resolve().parents[2] / "pkg/render/light/area_table.blood"


def strata(side):
    steps = (np.arange(side) + 0.5) / side
    a, b = np.meshgrid(steps, steps, indexing="ij")
    return a.ravel(), b.ravel()


FIRST, SECOND = strata(SIDE)
TURN = 2.0 * np.pi * SECOND
ROUND = np.stack([np.sqrt(FIRST) * np.cos(TURN), np.sqrt(FIRST) * np.sin(TURN), np.sqrt(1.0 - FIRST)])


def lobe(view, light, alpha):
    half = light + view[:, None]
    half = half / np.linalg.norm(half, axis=0)
    a2 = alpha * alpha
    n_dot_l = np.maximum(light[2], 0.0)
    n_dot_v = view[2]
    n_dot_h = np.maximum(half[2], 0.0)
    v_dot_h = np.maximum(view @ half, 1e-9)
    spread = (n_dot_h * a2 - n_dot_h) * n_dot_h + 1.0
    facets = a2 / (np.pi * spread * spread)
    seen = n_dot_l * np.sqrt((n_dot_v - a2 * n_dot_v) * n_dot_v + a2)
    seen = seen + n_dot_v * np.sqrt((n_dot_l - a2 * n_dot_l) * n_dot_l + a2)
    value = np.where(light[2] > 0.0, facets * 0.5 / np.maximum(seen, 1e-12) * n_dot_l, 0.0)
    return value, facets * n_dot_h / (4.0 * v_dot_h)


def mirrored(view, alpha):
    top = np.sqrt((1.0 - FIRST) / (1.0 + (alpha * alpha - 1.0) * FIRST))
    side = np.sqrt(np.maximum(1.0 - top * top, 0.0))
    half = np.stack([side * np.cos(TURN), side * np.sin(TURN), top])
    return 2.0 * (view @ half) * half - view[:, None]


def bent(matrix, light):
    back = np.linalg.inv(matrix)
    flat = back @ light
    length = np.linalg.norm(flat, axis=0)
    return np.maximum(flat[2], 0.0) / (np.pi * length**4) * abs(np.linalg.det(back))


def matrix_of(frame, p):
    wide, tall, lean = max(p[0], 1e-5), max(p[1], 1e-5), p[2]
    return frame @ np.array([[wide, 0.0, lean], [0.0, tall, 0.0], [0.0, 0.0, 1.0]])


class Lobe:
    def __init__(self, view, alpha):
        self.view = view
        self.alpha = alpha
        self.light = mirrored(view, alpha)
        value, chance = lobe(view, self.light, alpha)
        weight = np.where(chance > 0.0, value / np.maximum(chance, 1e-30), 0.0)
        self.total = weight.mean()
        mean = (self.light * weight).mean(axis=1)
        mean[1] = 0.0
        mean = mean / np.linalg.norm(mean)
        self.frame = np.array([[mean[2], 0.0, mean[0]], [0.0, 1.0, 0.0], [-mean[0], 0.0, mean[2]]])
        self.value = value / self.total
        self.chance = chance

    def miss(self, p):
        matrix = matrix_of(self.frame, p)
        own = bent(matrix, self.light)
        first = np.abs(self.value - own) ** 3 / (self.chance + own + 1e-30)
        light = matrix @ ROUND
        light = light / np.linalg.norm(light, axis=0)
        value, chance = lobe(self.view, light, self.alpha)
        own = bent(matrix, light)
        second = np.abs(value / self.total - own) ** 3 / (chance + own + 1e-30)
        return first.mean() + second.mean()


def descend(cost, start, step, rounds):
    count = len(start)
    points = [np.array(start, dtype=float)]
    for k in range(count):
        moved = np.array(start, dtype=float)
        moved[k] += step * max(abs(moved[k]), 0.05)
        points.append(moved)
    costs = [cost(p) for p in points]
    for _ in range(rounds):
        order = np.argsort(costs)
        points = [points[k] for k in order]
        costs = [costs[k] for k in order]
        if costs[-1] - costs[0] <= 1e-6 * costs[0]:
            break
        center = sum(points[:-1]) / count
        away = center + (center - points[-1])
        reached = cost(away)
        if reached < costs[0]:
            further = center + 2.0 * (center - points[-1])
            tried = cost(further)
            if tried < reached:
                points[-1], costs[-1] = further, tried
            else:
                points[-1], costs[-1] = away, reached
        elif reached < costs[-2]:
            points[-1], costs[-1] = away, reached
        else:
            nearer = center + 0.5 * (points[-1] - center)
            tried = cost(nearer)
            if tried < costs[-1]:
                points[-1], costs[-1] = nearer, tried
            else:
                points = [points[0] + 0.5 * (p - points[0]) for p in points]
                costs = [cost(p) for p in points]
    best = int(np.argmin(costs))
    return points[best], costs[best]


def fit():
    table = np.zeros((SIZE, SIZE, 4))
    first = np.array([1.0, 1.0, 0.0])
    for i in reversed(range(SIZE)):
        alpha = max(i / (SIZE - 1), LOWEST) ** 2
        last = first
        for j in range(SIZE):
            cosine = max(1.0 - (j / (SIZE - 1)) ** 2, 0.004)
            view = np.array([np.sqrt(1.0 - cosine * cosine), 0.0, cosine])
            one = Lobe(view, alpha)
            if j == 0:
                one.frame = np.eye(3)
                found, _ = descend(lambda p: one.miss([p[0], p[0], 0.0]), [first[0]], 0.1, 120)
                last = np.array([found[0], found[0], 0.0])
                first = last
            else:
                last, _ = descend(one.miss, last, 0.1, 240)
            back = np.linalg.inv(matrix_of(one.frame, last))
            back = back / back[1][1]
            table[i][j] = [back[0][0], back[0][2], back[2][0], back[2][2]]
        print(f"row {i}: {table[i][0]} {table[i][SIZE // 2]} {table[i][-1]}", file=sys.stderr)
    return table


def half_bits(value):
    return struct.unpack("<H", struct.pack("<e", value))[0]


def main():
    table = fit()
    words = []
    for row in table:
        for a, b, c, d in row:
            words.append(half_bits(a) | half_bits(b) << 16)
            words.append(half_bits(c) | half_bits(d) << 16)
    lines = ["namespace bitey.render", "", f"pub const AREA_TABLE_SIZE: u32 = {SIZE}", f"pub const AREA_TABLE: [u32; {len(words)}] = ["]
    for k in range(0, len(words), 16):
        lines.append("    " + ", ".join(f"0x{w:08X}" for w in words[k : k + 16]) + ",")
    lines[-1] = lines[-1].rstrip(",")
    lines.append("]")
    generated.write_or_check("area", {TARGET: "\n".join(lines) + "\n"})


if __name__ == "__main__":
    main()
