import bpy
import looks


def start(samples=1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    looks.forget()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.use_denoising = False
    preferences = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            preferences.compute_device_type = kind
        except TypeError:
            continue
        preferences.get_devices()
        if any(device.type == kind for device in preferences.devices):
            for device in preferences.devices:
                device.use = device.type == kind
            scene.cycles.device = "GPU"
            break


def unwrap(item, margin):
    bpy.context.view_layer.objects.active = item
    item.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=margin, area_weight=0.0, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def flat_unwrap(item, half):
    layer = item.data.uv_layers.new(name="UVMap")
    for loop in item.data.loops:
        x, y, _ = item.data.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = (x / half * 0.5 + 0.5, y / half * 0.5 + 0.5)


def wire(material, kind):
    found = looks.look_of(material)
    n, tree = found.nodes, material.node_tree
    out = next((node for node in tree.nodes if node.type == "OUTPUT_MATERIAL"), None) or tree.nodes.new("ShaderNodeOutputMaterial")
    if kind == "normal":
        soft = {}
        if found.round > 0.0:
            soft["Normal"] = n.out(n.node("ShaderNodeBevel", {0: found.round}, samples=8))
        bump = n.node("ShaderNodeBump", {"Strength": 1.0, "Distance": 1.0, "Height": found.height, **soft})
        shader = n.node("ShaderNodeBsdfDiffuse", {"Normal": n.out(bump)})
    else:
        if kind == "color":
            value = found.color
        elif kind == "glow":
            value = found.glow
        else:
            value = n.out(n.node("ShaderNodeCombineColor", {0: n.open(0.35), 1: n.clamp(found.roughness), 2: found.metallic}))
        shader = n.node("ShaderNodeEmission", {0: value})
    tree.links.new(shader.outputs[0], out.inputs[0])


def bake(item, size, *, lamps=False):
    images = {}
    scene = bpy.context.scene
    kinds = [("color", 24), ("surface", 32), ("normal", 32)] + ([("glow", 4)] if lamps else [])
    bpy.ops.object.select_all(action="DESELECT")
    item.select_set(True)
    bpy.context.view_layer.objects.active = item
    for kind, samples in kinds:
        image = bpy.data.images.new(f"{item.name}_{kind}", size, size, alpha=False, is_data=kind not in ("color", "glow"))
        scene.cycles.samples = samples
        for slot in item.material_slots:
            wire(slot.material, kind)
            nodes = slot.material.node_tree.nodes
            holder = nodes.get("Baked") or nodes.new("ShaderNodeTexImage")
            holder.name, holder.image = "Baked", image
            nodes.active = holder
        bpy.ops.object.bake(type="NORMAL" if kind == "normal" else "EMIT", margin=max(size // 256, 4), use_clear=True)
        images[kind] = image
    return images


def dress(item, images, coats):
    names = {}
    for index, slot in enumerate(item.material_slots):
        found = looks.look_of(slot.material)
        kind = next((name for name, owners in coats.items() if looks.LOOKS_BY.get(id(found)) in owners), "Rest")
        names.setdefault(kind, []).append(index)
    kinds = list(names)
    of_slot = {index: kinds.index(kind) for kind, slots in names.items() for index in slots}
    slots = [of_slot[face.material_index] for face in item.data.polygons]
    item.data.materials.clear()
    for kind in kinds:
        item.data.materials.append(finished(f"{item.name} {kind}", images, kind))
    item.data.polygons.foreach_set("material_index", slots)


def finished(name, images, kind):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    shader = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")

    def picture(key):
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = images[key]
        return node.outputs[0]

    tree.links.new(picture("color"), shader.inputs["Base Color"])
    parts = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(picture("surface"), parts.inputs[0])
    tree.links.new(parts.outputs[1], shader.inputs["Roughness"])
    tree.links.new(parts.outputs[2], shader.inputs["Metallic"])
    normal = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(picture("normal"), normal.inputs["Color"])
    tree.links.new(normal.outputs[0], shader.inputs["Normal"])
    extra = bpy.data.node_groups.get("glTF Material Output")
    if extra is None:
        extra = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        extra.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    group = tree.nodes.new("ShaderNodeGroup")
    group.node_tree = extra
    tree.links.new(parts.outputs[0], group.inputs["Occlusion"])
    if kind == "Paint":
        shader.inputs["Coat Weight"].default_value = 0.35
        shader.inputs["Coat Roughness"].default_value = 0.06
    if kind.startswith("Lamp"):
        tree.links.new(picture("glow"), shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = 1.0
    return material


def export(items, path):
    bpy.ops.object.select_all(action="DESELECT")
    for item in items:
        for name in ("Local", "Seed"):
            if name in item.data.attributes:
                item.data.attributes.remove(item.data.attributes[name])
        item.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_tangents=True, export_animations=False, export_yup=True)
