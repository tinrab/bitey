import math
import sys
from pathlib import Path

import generated

LOWEST = 0.045
POWER = 1.6
TARGET = Path(__file__).resolve().parents[2] / "pkg/render/shaders/brdf_terms.wgsl"


def integrate(roughness, n_dot_v, rings, turns):
    alpha = roughness * roughness
    a2 = alpha * alpha
    side = math.sqrt(1.0 - n_dot_v * n_dot_v)
    around = [math.cos(math.pi * (j + 0.5) / turns) for j in range(turns)]
    view_part = math.sqrt((n_dot_v - a2 * n_dot_v) * n_dot_v + a2)
    scale = 0.0
    bias = 0.0
    for i in range(rings):
        t = (i + 0.5) / rings
        part = t * t * (3.0 - 2.0 * t)
        weight = 6.0 * t * (1.0 - t) / rings
        n_dot_h = math.sqrt((1.0 - part) / (1.0 + (a2 - 1.0) * part))
        sine = math.sqrt(max(0.0, 1.0 - n_dot_h * n_dot_h))
        for turn in around:
            v_dot_h = side * sine * turn + n_dot_v * n_dot_h
            if v_dot_h <= 0.0:
                continue
            n_dot_l = 2.0 * v_dot_h * n_dot_h - n_dot_v
            if n_dot_l <= 0.0:
                continue
            light_part = math.sqrt((n_dot_l - a2 * n_dot_l) * n_dot_l + a2)
            visibility = 0.5 / (n_dot_l * view_part + n_dot_v * light_part)
            shown = weight * visibility * n_dot_l * 4.0 * v_dot_h / n_dot_h
            edge = (1.0 - v_dot_h) ** 5
            scale += shown * (1.0 - edge)
            bias += shown * edge
    return scale / turns, bias / turns


def monomial(name, roughness, n_dot_v):
    parts = {"r": roughness, "v": n_dot_v, "a": roughness * roughness, "1": 1.0}
    out = 1.0
    for letter in name:
        out *= parts[letter]
    return out


def solve(rows, right):
    count = len(rows[0])
    sizes = [math.sqrt(sum(row[k] ** 2 for row in rows)) for k in range(count)]
    grid = []
    for i in range(count):
        line = [sum(row[i] * row[j] for row in rows) / (sizes[i] * sizes[j]) for j in range(count)]
        line[i] += 1e-12
        line.append(sum(row[i] * y for row, y in zip(rows, right)) / sizes[i])
        grid.append(line)
    for i in range(count):
        top = max(range(i, count), key=lambda k: abs(grid[k][i]))
        grid[i], grid[top] = grid[top], grid[i]
        for k in range(count):
            if k != i:
                part = grid[k][i] / grid[i][i]
                grid[k] = [x - part * y for x, y in zip(grid[k], grid[i])]
    return [grid[i][count] / grid[i][i] / sizes[i] for i in range(count)]


class Ratio:
    def __init__(self, front, above, below, fixed):
        self.front = front
        self.above = above
        self.below = below
        self.fixed = fixed
        self.over = []
        self.under = []

    def bottom(self, r, v):
        return monomial(self.fixed, r, v) + sum(c * monomial(n, r, v) for c, n in zip(self.under, self.below))

    def at(self, r, v):
        top = sum(c * monomial(n, r, v) for c, n in zip(self.over, self.above))
        return self.front(r, v) * top / self.bottom(r, v)

    def fit(self, places, values):
        weights = [1.0 / monomial(self.fixed, r, v) for r, v in places]
        best = None
        for _ in range(60):
            rows = []
            right = []
            for (r, v), y, w in zip(places, values, weights):
                front = self.front(r, v)
                rows.append([w * front * monomial(n, r, v) for n in self.above] + [-w * y * monomial(n, r, v) for n in self.below])
                right.append(w * y * monomial(self.fixed, r, v))
            found = solve(rows, right)
            self.over = [round(c, 5) for c in found[: len(self.above)]]
            self.under = [round(c, 5) for c in found[len(self.above) :]]
            bottoms = [self.bottom(r, v) for r, v in places]
            weights = [1.0 / max(abs(b), 1e-9) for b in bottoms]
            if min(bottoms) > 0.0:
                worst = max(abs(self.at(r, v) - y) for (r, v), y in zip(places, values))
                if best is None or worst < best[0]:
                    best = (worst, self.over, self.under)
        _, self.over, self.under = best


def nodes(count, shift):
    steps = [(i + shift) / (count - 1 + 2 * shift) for i in range(count)]
    return [(LOWEST + (1.0 - LOWEST) * x, 0.0005 + 0.9995 * y**POWER) for x in steps for y in steps]


def spelled(name):
    return " * ".join({"r": "roughness", "v": "n_dot_v", "a": "alpha"}[letter] for letter in name)


def joined(first, values, names):
    out = first
    for value, name in zip(values, names):
        text = f"{abs(value):.5f}" + ("" if name == "1" else " * " + spelled(name))
        if not out:
            out = text if value >= 0.0 else "-" + text
        else:
            out += (" + " if value >= 0.0 else " - ") + text
    return out


def shader(loss, edge):
    return f"""fn environment_terms(roughness: f32, n_dot_v: f32) -> vec2f {{
    let alpha = roughness * roughness;
    let lost_top = {joined("", loss.over, loss.above)};
    let lost_bottom = {joined(spelled(loss.fixed), loss.under, loss.below)};
    let lost = saturate(alpha * alpha * n_dot_v * lost_top / lost_bottom);
    let away = 1.0 - n_dot_v;
    let away_squared = away * away;
    let edge_top = {joined("", edge.over, edge.above)};
    let edge_bottom = {joined(spelled(edge.fixed), edge.under, edge.below)};
    let edge = clamp(away_squared * away_squared * away * edge_top / edge_bottom, 0.0, 1.0 - lost);
    return vec2f(1.0 - lost - edge, edge);
}}
"""


def main():
    places = nodes(29, 0.0)
    found = [integrate(r, v, 128, 96) for r, v in places]
    loss = Ratio(lambda r, v: r**4 * v, ["1", "r", "rr", "v"], ["aaa", "aav", "avv", "aa", "av", "vv"], "vvv")
    loss.fit(places, [1.0 - scale - edge for scale, edge in found])
    edge = Ratio(lambda r, v: (1.0 - v) ** 5, ["1", "r", "v", "rr", "rv", "vv"], ["a", "av", "vv", "aa"], "v")
    edge.fit(places, [e for _, e in found])
    for i in range(201):
        for j in range(401):
            r, v = LOWEST + (1.0 - LOWEST) * i / 200, 0.0001 + 0.9999 * (j / 400) ** 2
            if loss.bottom(r, v) <= 0.0 or edge.bottom(r, v) <= 0.0:
                sys.exit(f"the fit has a pole near roughness {r:.3f} and cosine {v:.4f}")
    grazing = [(LOWEST + (1.0 - LOWEST) * i / 23, v) for i in range(24) for v in (0.0001, 0.001, 0.003, 0.006)]
    for name, others in (("between the fitted places", nodes(24, 0.4)), ("below a cosine of 0.01", grazing)):
        errors = ([], [])
        for r, v in others:
            scale, bias = integrate(r, v, 256, 192)
            lost = min(max(loss.at(r, v), 0.0), 1.0)
            fitted = min(max(edge.at(r, v), 0.0), 1.0 - lost)
            errors[0].append(abs(1.0 - lost - fitted - scale))
            errors[1].append(abs(fitted - bias))
        for part, all_errors in zip(("scale", "bias"), errors):
            mean = math.sqrt(sum(e * e for e in all_errors) / len(all_errors))
            print(f"{part} {name}: worst {max(all_errors):.4f}, root mean square {mean:.4f}")
    generated.write_or_check("brdf", {TARGET: shader(loss, edge)})


main()
