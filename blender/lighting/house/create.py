"""Create a fresh linked lighting rig. Never replace the saved house or open artist file."""
import argparse
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "blender/scripts"))
from privacy import forget_local_paths

C = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))


def linear(value):
    return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=HERE / "house-lighting.blend")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    output = args.output.resolve()
    if output.exists() or not output.is_relative_to(ROOT) or output.suffix != ".blend":
        raise ValueError("Choose a fresh .blend path in this checkout")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    source = ROOT / "blender/levels/house/house.blend"
    roots = ["World visual meshes", "Semantic markers - wire", "Lighting"]
    with bpy.data.libraries.load(str(source), link=True) as (available, linked):
        if not set(roots) <= set(available.collections):
            raise ValueError("Missing saved house collections")
        linked.collections = roots
    for collection in linked.collections:
        scene.collection.children.link(collection)
    candles = bpy.data.collections.new("House candle lighting")
    scene.collection.children.link(candles)
    identities = []
    for level, zone in [(-1, "cellar"), (0, "ground"), (1, "upper")]:
        elevation = level * 3
        placements = [([-15.8, 1.45, -5.8], [-10, .3, -.3]),
                      ([-3, 1.45, .8], [-6, .3, -5.3])]
        if level == 0:
            placements = [([-8.5, 1.45, -1.8], [-15, .3, -2.2]),
                          ([-1, 1.45, .8], [-4, 1, -3])]
        for index, (position, target) in enumerate(placements):
            position[1] += elevation
            target[1] += elevation
            identity = "house.candle." + zone + "." + str(index)
            data = bpy.data.lights.new(identity, "SPOT")
            data.energy = 600
            data.color = [linear(v) for v in [1, .68, .40]]
            data.spot_size = math.radians(140)
            data.spot_blend = 1 - 75 / 140
            data.shadow_soft_size = .08
            data.use_shadow = True
            data.use_custom_distance = True
            data.cutoff_distance = 10
            obj = bpy.data.objects.new(identity, data)
            candles.objects.link(obj)
            obj.location = C.transposed() @ Vector(position)
            obj.rotation_euler = (C.transposed() @ Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()
            obj["ld_id"], obj["ld_kind"], obj["ld_zone"] = identity, "house-light", zone
            obj["ld_native_intensity"] = 30_000
            identities.append(identity)
    scene["ld_house_lighting"] = json.dumps({"version": 1, "lights": identities, "nativeExposure": 2}, sort_keys=True)
    scene.world = bpy.data.worlds.new("House lighting black environment")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 512
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.diffuse_bounces = 4
    scene.cycles.max_bounces = 8
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 1
    output.parent.mkdir(parents=True, exist_ok=True)
    forget_local_paths(output)
    bpy.ops.wm.save_as_mainfile(filepath=str(output), check_existing=True)
    print("Created linked house lighting rig; canonical house untouched")


if __name__ == "__main__":
    main()
