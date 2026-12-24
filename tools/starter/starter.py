import json
import math
import struct
import sys
import wave
from pathlib import Path

RATE = 24000


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(v):
    size = math.sqrt(sum(x * x for x in v))
    return tuple(x / size for x in v)


class Mesh:
    def __init__(self):
        self.positions = []
        self.normals = []
        self.indices = []

    def fan(self, points, normals=None):
        a, b, c = points[:3]
        flat = unit(cross(tuple(b[i] - a[i] for i in range(3)), tuple(c[i] - a[i] for i in range(3))))
        first = len(self.positions)
        self.positions += points
        self.normals += normals or [flat] * len(points)
        for k in range(1, len(points) - 1):
            self.indices += [first, first + k, first + k + 1]

    def face(self, points):
        middle = [sum(p[i] for p in points) for i in range(3)]
        a, b, c = points[:3]
        facing = cross(tuple(b[i] - a[i] for i in range(3)), tuple(c[i] - a[i] for i in range(3)))
        self.fan(points if sum(facing[i] * middle[i] for i in range(3)) > 0 else points[::-1])


def box(x, y, z, cut):
    half = (x / 2, y / 2, z / 2)
    mesh = Mesh()

    def corner(signs, axis):
        return tuple(signs[i] * (half[i] if i == axis else half[i] - cut) for i in range(3))

    sides = (-1, 1)
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for side in sides:
            signs = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                s = [0, 0, 0]
                s[axis], s[u], s[v] = side, a, b
                signs.append(s)
            mesh.face([corner(s, axis) for s in signs])
        for a in sides:
            for b in sides:
                ends = []
                for along in sides:
                    s = [0, 0, 0]
                    s[axis], s[u], s[v] = along, a, b
                    ends.append(s)
                mesh.face([corner(ends[0], u), corner(ends[0], v), corner(ends[1], v), corner(ends[1], u)])
    for a in sides:
        for b in sides:
            for c in sides:
                mesh.face([corner((a, b, c), axis) for axis in range(3)])
    return mesh


def wheel(radius, width, steps):
    mesh = Mesh()
    ring = [(math.cos(k * math.tau / steps), math.sin(k * math.tau / steps)) for k in range(steps)]
    for k in range(steps):
        (y0, z0), (y1, z1) = ring[k], ring[(k + 1) % steps]
        points = [(x * width / 2, y * radius, z * radius) for x, y, z in ((1, y0, z0), (-1, y0, z0), (-1, y1, z1), (1, y1, z1))]
        mesh.fan(points, [(0.0, y0, z0), (0.0, y0, z0), (0.0, y1, z1), (0.0, y1, z1)])
    for side in (-1, 1):
        points = [(side * width / 2, y * radius, z * radius) for y, z in ring]
        mesh.fan(points if side > 0 else points[::-1])
    return mesh


def model(path):
    materials = [
        {"name": "paint", "pbrMetallicRoughness": {"baseColorFactor": [0.82, 0.13, 0.05, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.35}},
        {"name": "rubber", "pbrMetallicRoughness": {"baseColorFactor": [0.02, 0.02, 0.025, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.85}},
        {"name": "glass", "pbrMetallicRoughness": {"baseColorFactor": [0.05, 0.12, 0.18, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.08}},
        {"name": "lamp", "pbrMetallicRoughness": {"baseColorFactor": [1.0, 0.9, 0.6, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.4}, "emissiveFactor": [1.0, 0.8, 0.45]},
    ]
    shapes = [
        ("hull", box(0.86, 0.3, 1.3, 0.06), 0),
        ("cabin", box(0.66, 0.3, 0.6, 0.08), 2),
        ("roof", box(0.6, 0.06, 0.5, 0.02), 0),
        ("wheel", wheel(0.24, 0.2, 20), 1),
        ("lamp", box(0.16, 0.12, 0.06, 0.02), 3),
    ]
    places = [
        ("hull", 0, (0.0, 0.38, 0.0)),
        ("cabin", 1, (0.0, 0.64, -0.12)),
        ("roof", 2, (0.0, 0.81, -0.12)),
        ("front left wheel", 3, (0.47, 0.24, 0.42)),
        ("front right wheel", 3, (-0.47, 0.24, 0.42)),
        ("back left wheel", 3, (0.47, 0.24, -0.42)),
        ("back right wheel", 3, (-0.47, 0.24, -0.42)),
        ("left lamp", 4, (0.27, 0.4, 0.65)),
        ("right lamp", 4, (-0.27, 0.4, 0.65)),
    ]
    data = bytearray()
    views, accessors, meshes = [], [], []

    def store(raw, target, accessor):
        while len(data) % 4:
            data.append(0)
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw), "target": target})
        data.extend(raw)
        accessors.append({"bufferView": len(views) - 1, **accessor})
        return len(accessors) - 1

    for name, mesh, material in shapes:
        lows = [min(p[i] for p in mesh.positions) for i in range(3)]
        highs = [max(p[i] for p in mesh.positions) for i in range(3)]
        lows, highs = (list(struct.unpack("<3f", struct.pack("<3f", *v))) for v in (lows, highs))
        count = len(mesh.positions)
        position = store(b"".join(struct.pack("<3f", *p) for p in mesh.positions), 34962, {"componentType": 5126, "count": count, "type": "VEC3", "min": lows, "max": highs})
        normal = store(b"".join(struct.pack("<3f", *n) for n in mesh.normals), 34962, {"componentType": 5126, "count": count, "type": "VEC3"})
        index = store(struct.pack(f"<{len(mesh.indices)}H", *mesh.indices), 34963, {"componentType": 5123, "count": len(mesh.indices), "type": "SCALAR"})
        meshes.append({"name": name, "primitives": [{"attributes": {"POSITION": position, "NORMAL": normal}, "indices": index, "material": material}]})
    while len(data) % 4:
        data.append(0)
    root = {
        "asset": {"version": "2.0"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(places)))}],
        "nodes": [{"name": name, "mesh": mesh, "translation": list(at)} for name, mesh, at in places],
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(data)}],
    }
    text = json.dumps(root, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    chunks = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(data), 0x004E4942) + bytes(data)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(chunks)) + chunks)


def sound(path, notes, seconds):
    samples = [0.0] * int(RATE * seconds)
    for start, pitch, volume, fade in notes:
        first = int(start * RATE)
        for i in range(first, len(samples)):
            t = (i - first) / RATE
            tone = math.sin(math.tau * pitch * t) + 0.35 * math.sin(math.tau * pitch * 2.0 * t) + 0.12 * math.sin(math.tau * pitch * 3.0 * t)
            samples[i] += tone * volume * min(t / 0.004, 1.0) * math.exp(-t / fade)
    tail = int(RATE * 0.02)
    for k in range(tail):
        samples[-1 - k] *= k / tail
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b"".join(struct.pack("<h", round(max(-1.0, min(1.0, s)) * 32767)) for s in samples))


def main():
    root = Path(sys.argv[1])
    for name in ("models", "sounds"):
        (root / name).mkdir(parents=True, exist_ok=True)
    model(root / "models/rover.glb")
    sound(root / "sounds/gem.wav", [(0.0, 880.0, 0.3, 0.07), (0.07, 1318.5, 0.35, 0.12)], 0.5)
    sound(root / "sounds/end.wav", [(0.0, 659.3, 0.3, 0.2), (0.2, 523.3, 0.3, 0.25), (0.42, 392.0, 0.35, 0.35)], 1.4)


main()
