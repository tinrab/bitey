import bpy


def rgb(code):
    def linear(value):
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

    return tuple(linear(int(code[k : k + 2], 16) / 255.0) for k in (0, 2, 4))


class Value:
    def __init__(self, nodes, socket):
        self.nodes = nodes
        self.socket = socket

    def __add__(self, other):
        return self.nodes.math("ADD", self, other)

    def __radd__(self, other):
        return self.nodes.math("ADD", other, self)

    def __sub__(self, other):
        return self.nodes.math("SUBTRACT", self, other)

    def __rsub__(self, other):
        return self.nodes.math("SUBTRACT", other, self)

    def __mul__(self, other):
        return self.nodes.math("MULTIPLY", self, other)

    def __rmul__(self, other):
        return self.nodes.math("MULTIPLY", other, self)

    def __truediv__(self, other):
        return self.nodes.math("DIVIDE", self, other)

    def __neg__(self):
        return self.nodes.math("MULTIPLY", self, -1.0)

    def __abs__(self):
        return self.nodes.math("ABSOLUTE", self)


class Nodes:
    def __init__(self, tree):
        self.tree = tree
        self.kept = {}

    def node(self, kind, inputs=None, **settings):
        node = self.tree.nodes.new(kind)
        for name, setting in settings.items():
            setattr(node, name, setting)
        for key, value in (inputs or {}).items():
            self.plug(node.inputs[key], value)
        return node

    def plug(self, socket, value):
        if isinstance(value, Value):
            self.tree.links.new(value.socket, socket)
        elif isinstance(value, tuple) and len(value) == 3 and socket.type == "RGBA":
            socket.default_value = (*value, 1.0)
        else:
            socket.default_value = value

    def out(self, node, index=0):
        return Value(self, node.outputs[index])

    def math(self, operation, first, second=0.0, third=0.0):
        return self.out(self.node("ShaderNodeMath", {0: first, 1: second, 2: third}, operation=operation))

    def low(self, first, second):
        return self.math("MINIMUM", first, second)

    def high(self, first, second):
        return self.math("MAXIMUM", first, second)

    def clamp(self, value):
        return self.low(self.high(value, 0.0), 1.0)

    def step(self, value, low, high):
        return self.out(self.node("ShaderNodeMapRange", {0: value, 1: low, 2: high}, interpolation_type="SMOOTHSTEP"))

    def mix(self, first, second, weight):
        return self.out(self.node("ShaderNodeMix", {0: weight, 2: first, 3: second}, data_type="FLOAT"))

    def tint(self, first, second, weight):
        return self.out(self.node("ShaderNodeMix", {0: weight, 6: first, 7: second}, data_type="RGBA"), 2)

    def shade(self, color, amount):
        grey = self.out(self.node("ShaderNodeCombineColor", {0: amount, 1: amount, 2: amount}))
        return self.out(self.node("ShaderNodeMix", {0: 1.0, 6: color, 7: grey}, data_type="RGBA", blend_type="MULTIPLY"), 2)

    def once(self, name, make):
        if name not in self.kept:
            self.kept[name] = make()
        return self.kept[name]

    @property
    def local(self):
        return self.once("local", lambda: self.out(self.node("ShaderNodeAttribute", attribute_name="Local"), 1))

    @property
    def seed(self):
        return self.once("seed", lambda: self.out(self.node("ShaderNodeAttribute", attribute_name="Seed"), 2))

    @property
    def place(self):
        return self.once("place", lambda: self.out(self.node("ShaderNodeNewGeometry")))

    def parts(self, vector):
        node = self.node("ShaderNodeSeparateXYZ", {0: vector})
        return [self.out(node, k) for k in range(3)]

    def vector(self, x, y, z):
        return self.out(self.node("ShaderNodeCombineXYZ", {0: x, 1: y, 2: z}))

    @property
    def spot(self):
        def make():
            x, y, z = self.parts(self.local)
            return self.vector(x + self.seed * 37.0, y + self.seed * 11.0, z)

        return self.once("spot", make)

    def noise(self, scale, detail=3.0, rough=0.5, at=None, bend=0.0):
        inputs = {"Vector": at or self.spot, "Scale": scale, "Detail": detail, "Roughness": rough, "Distortion": bend}
        return self.out(self.node("ShaderNodeTexNoise", inputs))

    def cracks(self, scale, at=None):
        return self.out(self.node("ShaderNodeTexVoronoi", {"Vector": at or self.spot, "Scale": scale}, feature="DISTANCE_TO_EDGE"))

    def cells(self, scale, at=None):
        return self.out(self.node("ShaderNodeTexVoronoi", {"Vector": at or self.spot, "Scale": scale}))

    def edge(self, radius):
        round_normal = self.out(self.node("ShaderNodeBevel", {0: radius}, samples=8))
        own = self.out(self.node("ShaderNodeNewGeometry"), 1)
        together = self.node("ShaderNodeVectorMath", {0: round_normal, 1: own}, operation="DOT_PRODUCT")
        bent = self.clamp((1.0 - self.out(together, 1)) * 3.4)
        return bent * self.step(self.open(radius * 2.0), 0.35, 0.6)

    def open(self, distance):
        return self.once(
            f"open {distance}",
            lambda: self.out(self.node("ShaderNodeAmbientOcclusion", {1: distance}, samples=8, only_local=True), 1),
        )

    @property
    def up(self):
        return self.once("up", lambda: self.parts(self.out(self.node("ShaderNodeNewGeometry"), 1))[2])
