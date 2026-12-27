import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import baking
import car
import props
import shapes
import yard

COATS = {"Paint": ("body",), "Lamp": ("lamp",), "Lamp Tail": ("tail",)}

MODELS = {
    "car": (car.car, 4096),
    "wheel": (car.wheel, 2048),
    "crate": (props.crate, 2048),
    "carton": (props.carton, 2048),
    "case": (props.case, 2048),
    "barrel": (props.barrel, 2048),
    "barrel_yellow": (props.barrel_yellow, 2048),
    "cone": (props.cone, 1024),
    "pallet": (props.pallet, 2048),
    "tire": (props.loose_tire, 2048),
    "barrier": (props.barrier, 2048),
    "ramp": (props.ramp, 2048),
    "container_teal": (yard.container_teal, 4096),
    "container_rust": (yard.container_rust, 4096),
    "container_bone": (yard.container_bone, 4096),
    "container_blue": (yard.container_blue, 4096),
    "mast": (yard.mast, 1024),
    "hall": (yard.hall, 4096),
    "crane": (yard.crane, 2048),
    **{name: (yard.slab, 2048) for name in yard.SLABS},
}


def build(name, out, is_draft):
    make, size = MODELS[name]
    size = size // 4 if is_draft else size
    baking.start()
    model = shapes.Model(name)
    if name in yard.SLABS:
        make(model, name)
    else:
        make(model)
    item = model.join()
    if name in yard.SLABS:
        baking.flat_unwrap(item, yard.SLAB)
    else:
        baking.unwrap(item, 0.0015)
    lamps = any(shapes.glows(slot.material) for slot in item.material_slots)
    baking.dress(item, baking.bake(item, size, lamps=lamps), COATS)
    part = out / f"{name}.part.glb"
    baking.export([item], part)
    part.replace(out / f"{name}.glb")
    item.data.calc_loop_triangles()
    print(f"{name}: {len(item.data.loop_triangles)} triangles, {size} pixels")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--draft", action="store_true")
    parser.add_argument("--missing", action="store_true")
    parser.add_argument("names", nargs="*")
    asked = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    asked.out.mkdir(parents=True, exist_ok=True)
    for name in asked.names or MODELS:
        if not (asked.missing and (asked.out / f"{name}.glb").exists()):
            build(name, asked.out, asked.draft)


if __name__ == "__main__":
    main()
