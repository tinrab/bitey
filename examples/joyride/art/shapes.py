import random
from math import cos, pi, radians, sin

import bmesh
import bpy
import looks
from mathutils import Euler, Matrix, Vector


def turned(at=(0.0, 0.0, 0.0), turn=(0.0, 0.0, 0.0)):
    return Matrix.Translation(at) @ Euler([radians(a) for a in turn]).to_matrix().to_4x4()


def moved(part, at, turn=(0.0, 0.0, 0.0)):
    bmesh.ops.transform(part, matrix=turned(at, turn), verts=part.verts)
    return part


def box(size):
    part = bmesh.new()
    bmesh.ops.create_cube(part, size=1.0, matrix=Matrix.Diagonal((*size, 1.0)))
    return part


def loft(rings, *, closed=True, caps=True):
    part = bmesh.new()
    rows = [[part.verts.new(point) for point in ring] for ring in rings]
    count = len(rows[0])
    for low, high in zip(rows, rows[1:]):
        for k in range(count if closed else count - 1):
            m = (k + 1) % count
            part.faces.new((low[k], low[m], high[m], high[k]))
    if caps:
        part.faces.new(rows[0][::-1])
        part.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(part, faces=part.faces)
    return part


def prism(outline, height):
    return loft([[(x, y, -height / 2) for x, y in outline], [(x, y, height / 2) for x, y in outline]])


def side(outline, width):
    part = prism(outline, width)
    bmesh.ops.transform(part, matrix=Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), verts=part.verts)
    return part


def lathe(profile, sides=48, *, caps=True):
    part = bmesh.new()
    rows = []
    for radius, height in profile:
        if radius < 1e-6:
            rows.append([part.verts.new((0.0, 0.0, height))])
        else:
            rows.append([part.verts.new((radius * cos(2 * pi * k / sides), radius * sin(2 * pi * k / sides), height)) for k in range(sides)])
    for low, high in zip(rows, rows[1:]):
        for k in range(sides):
            m = (k + 1) % sides
            corners = [low[k % len(low)], low[m % len(low)], high[m % len(high)], high[k % len(high)]]
            own = list(dict.fromkeys(corners))
            if len(own) > 2:
                part.faces.new(own)
    for ring in (rows[0], rows[-1]):
        if caps and len(ring) > 1:
            part.faces.new(ring)
    bmesh.ops.recalc_face_normals(part, faces=part.faces)
    return part


def cylinder(radius, height, sides=32):
    return lathe([(radius, -height / 2), (radius, height / 2)], sides)


def arc(inner, outer, width, start, end, steps=24):
    rings = []
    for k in range(steps + 1):
        a = radians(start + (end - start) * k / steps)
        y, z = cos(a), sin(a)
        rings.append([(-width / 2, y * inner, z * inner), (width / 2, y * inner, z * inner), (width / 2, y * outer, z * outer), (-width / 2, y * outer, z * outer)])
    return loft(rings)


def pipe(path, radius, sides=12):
    points = [Vector(point) for point in path]
    rings = []
    across = None
    for k, point in enumerate(points):
        ahead = points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]
        ahead.normalize()
        if across is None:
            across = ahead.orthogonal()
        across = (across - ahead * across.dot(ahead)).normalized()
        other = ahead.cross(across)
        rings.append([tuple(point + (across * cos(2 * pi * s / sides) + other * sin(2 * pi * s / sides)) * radius) for s in range(sides)])
    return loft(rings)


def curved(path, radius, steps=5):
    points = [Vector(point) for point in path]
    out = [points[0]]
    for before, corner, after in zip(points, points[1:], points[2:]):
        start = corner + (before - corner).normalized() * radius
        end = corner + (after - corner).normalized() * radius
        for step in range(steps + 1):
            t = step / steps
            out.append(start.lerp(corner, t).lerp(corner.lerp(end, t), t))
    out.append(points[-1])
    return [tuple(point) for point in out]


def disc(radius, sides=48):
    part = lathe([(0.0, 0.0), *((radius * k / 8, 0.0) for k in range(1, 9))], sides, caps=False)
    part.normal_update()
    bmesh.ops.reverse_faces(part, faces=[face for face in part.faces if face.normal.z < 0.0])
    return part


def letters(text, height, depth=0.0008):
    curve = bpy.data.curves.new("Text", "FONT")
    curve.body = text
    curve.size = height * 1.38
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.extrude = depth / 2
    curve.resolution_u = 4
    item = bpy.data.objects.new("Text", curve)
    bpy.context.scene.collection.objects.link(item)
    bpy.context.view_layer.update()
    part = bmesh.new()
    mesh = item.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    part.from_mesh(mesh)
    bpy.data.objects.remove(item)
    bpy.data.curves.remove(curve)
    return part


def on_plane(corners, u, v, lift=0.0):
    a, b, c, d = [Vector(corner) for corner in corners]
    normal = (b - a).cross(d - a).normalized()
    return a.lerp(b, u).lerp(d.lerp(c, u), v) + normal * lift


def panel(corners, outline, low, high):
    return loft([[tuple(on_plane(corners, u, v, lift)) for u, v in outline] for lift in (low, high)])


def trim(outline, amount):
    points = [Vector(point) for point in outline]
    out = []
    for before, corner, after in zip(points[-1:] + points[:-1], points, points[1:] + points[:1]):
        for other in (before, after):
            out.append(tuple(corner + (other - corner).normalized() * min(amount, (other - corner).length * 0.45)))
    return out


class Model:
    def __init__(self, name):
        self.name = name
        self.rng = random.Random(name)
        self.parts = []

    def add(self, part, look, at=(0.0, 0.0, 0.0), turn=(0.0, 0.0, 0.0), *, bevel=0.0, steps=2, cuts=(), smooth=35.0, mirror=False, wrap=None, base=None):
        place = (base or Matrix.Identity(4)) @ turned(at, turn)
        copies = [place]
        if mirror:
            copies.append(Matrix.Diagonal((-1.0, 1.0, 1.0, 1.0)) @ place)
        made = [self.build(part, look, own, bevel, steps, cuts if k == 0 else [], smooth, wrap) for k, own in enumerate(copies)]
        part.free()
        self.parts += made
        return made[0]

    def build(self, part, look, place, bevel, steps, cuts, smooth, wrap):
        own = part.copy()
        bmesh.ops.transform(own, matrix=place, verts=own.verts)
        if place.determinant() < 0.0:
            bmesh.ops.reverse_faces(own, faces=own.faces)
        item = self.item(own, look)
        if bevel > 0.0:
            made = item.modifiers.new("Bevel", "BEVEL")
            made.width, made.segments, made.limit_method, made.angle_limit = bevel, steps, "ANGLE", radians(28.0)
            made.harden_normals = False
        cutters = []
        for shape, paint in cuts:
            cutter = self.item(shape.copy(), paint)
            cutter.hide_render = True
            cutters.append(cutter)
            made = item.modifiers.new("Cut", "BOOLEAN")
            made.operation, made.solver, made.object, made.material_mode = "DIFFERENCE", "MANIFOLD", cutter, "TRANSFER"
        if wrap is not None:
            made = item.modifiers.new("Wrap", "SHRINKWRAP")
            made.target, made.wrap_method, made.wrap_mode, made.offset = wrap[0], "NEAREST_SURFACEPOINT", "ABOVE_SURFACE", wrap[1]
        self.apply(item)
        for cutter in cutters:
            bpy.data.objects.remove(cutter)
        if not item.data.polygons:
            raise RuntimeError(f"{self.name}: a cut left nothing of a part")
        item.data.shade_smooth()
        item.data.set_sharp_from_angle(angle=radians(smooth))
        item.modifiers.new("Triangles", "TRIANGULATE")
        made = item.modifiers.new("Normals", "WEIGHTED_NORMAL")
        made.keep_sharp, made.weight = True, 80
        self.apply(item)
        self.note(item, place)
        return item

    def item(self, part, look):
        mesh = bpy.data.meshes.new(self.name)
        part.to_mesh(mesh)
        part.free()
        mesh.materials.append(look)
        item = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(item)
        return item

    def apply(self, item):
        bpy.context.view_layer.update()
        done = bpy.data.meshes.new_from_object(item.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        old = item.data
        item.modifiers.clear()
        item.data = done
        bpy.data.meshes.remove(old)

    def note(self, item, place):
        mesh, back = item.data, place.inverted()
        points = [back @ vertex.co for vertex in mesh.vertices]
        sizes = [max(p[k] for p in points) - min(p[k] for p in points) for k in range(3)] if points else [0, 0, 0]
        order = sorted(range(3), key=lambda k: -sizes[k])
        local = mesh.attributes.new("Local", "FLOAT_VECTOR", "POINT")
        local.data.foreach_set("vector", [p[k] for p in points for k in order])
        seed = mesh.attributes.new("Seed", "FLOAT", "POINT")
        seed.data.foreach_set("value", [self.rng.random()] * len(points))

    def drop(self, item):
        self.parts.remove(item)
        bpy.data.objects.remove(item)

    def print(self, text, look, height, at, turn, *, wrap=None, base=None):
        part = letters(text, height, 0.0008 if wrap is None else 0.0)
        if wrap is not None:
            low = min(v.co.y for v in part.verts)
            high = max(v.co.y for v in part.verts)
            left = min(v.co.x for v in part.verts)
            right = max(v.co.x for v in part.verts)
            for axis, start, end in ((0, left, right), (1, low, high)):
                normal = (1.0, 0.0, 0.0) if axis == 0 else (0.0, 1.0, 0.0)
                k = start + 0.02
                while k < end:
                    spot = tuple(k * n for n in normal)
                    bmesh.ops.bisect_plane(part, geom=part.verts[:] + part.edges[:] + part.faces[:], plane_co=spot, plane_no=normal)
                    k += 0.02
        return self.add(part, look, at, turn, wrap=wrap, base=base)

    def stencil(self, text, look, height, at, turn, wall):
        place = turned(at, turn)
        part = letters(text, height, 0.2)
        bmesh.ops.remove_doubles(part, verts=part.verts, dist=0.00001)
        bmesh.ops.transform(part, matrix=place, verts=part.verts)
        item = self.item(part, look)
        made = item.modifiers.new("Wall", "BOOLEAN")
        made.operation, made.solver, made.object, made.material_mode = "INTERSECT", "EXACT", wall, "INDEX"
        self.apply(item)
        item.data.materials.clear()
        item.data.materials.append(look)
        out = place.to_3x3() @ Vector((0.0, 0.0, 0.0015))
        for vertex in item.data.vertices:
            vertex.co += out
        for face in item.data.polygons:
            face.material_index = 0
        item.data.shade_flat()
        item.modifiers.new("Triangles", "TRIANGULATE")
        self.apply(item)
        self.note(item, place)
        self.parts.append(item)
        return item

    def join(self):
        bpy.ops.object.select_all(action="DESELECT")
        for item in self.parts:
            item.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        if len(self.parts) > 1:
            bpy.ops.object.join()
        item = bpy.context.view_layer.objects.active
        item.name = item.data.name = self.name
        self.parts = [item]
        return item


def glows(made):
    return looks.look_of(made).glow != (0.0, 0.0, 0.0)
