"""Create the assigned room comparison once in a fresh file; never overwrite artist work."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector, Quaternion

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
import shell
sys.path.insert(0, str(ROOT / "blender/scripts"))
from privacy import forget_local_paths

C = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))


def linear(value):
    return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4


def material(name, colour, roughness=.8, metallic=0):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    node = result.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value = (*[linear(v) for v in colour], 1)
    node.inputs["Roughness"].default_value = roughness
    node.inputs["Metallic"].default_value = metallic
    result.diffuse_color = (*[linear(v) for v in colour], 1)
    return result


def box(collection, identity, position, size, mat, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.name = identity
    obj["ld_id"] = identity
    obj.location = C.transposed() @ Vector(position)
    obj.dimensions = (size[0], size[2], size[1])
    if rotation is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = (C.transposed() @ rotation.to_matrix() @ C).to_quaternion()
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def spotlight(scene, identity, position, target, colour, energy, native_intensity, radius, softness):
    data = bpy.data.lights.new(identity, "SPOT")
    data.energy = energy
    data.color = [linear(v) for v in colour]
    data.spot_size = math.radians(110)
    data.spot_blend = 1 - 65 / 110
    data.shadow_soft_size = softness
    data.use_shadow = True
    data.use_custom_distance = True
    data.cutoff_distance = radius
    obj = bpy.data.objects.new(identity, data)
    scene.collection.children["Lights"].objects.link(obj)
    obj.location = C.transposed() @ Vector(position)
    destination = C.transposed() @ Vector(target)
    obj.rotation_euler = (destination - obj.location).to_track_quat("-Z", "Y").to_euler()
    obj["ld_id"] = identity
    obj["ld_native_intensity"] = native_intensity
    obj["ld_native_shadows"] = True
    return obj


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    output = args.output.resolve()
    if output.exists() or output.suffix != ".blend" or not output.is_relative_to(ROOT):
        raise ValueError("Use a fresh .blend destination within this checkout")
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    for col in list(bpy.data.collections):
        if col.users == 0:
            bpy.data.collections.remove(col)
    for name in ["Room surfaces", "Lights", "Reference actors"]:
        if name not in scene.collection.children:
            scene.collection.children.link(bpy.data.collections.new(name))
    plaster = material("Room plaster", [.40, .43, .47], .88)
    floor = material("Room floor", [.32, .23, .15], .76)
    material("Room roof", [.24, .26, .29], .9)
    wood = material("Dark oak", [.30, .15, .07], .65)
    stone = material("Hearth stone", [.24, .25, .28], .92)
    rug = material("Oxide rug", [.36, .10, .065], .95)
    iron = material("Iron", [.18, .20, .22], .32, .7)
    shell.create_controls(scene)
    shell.update_shell(scene)
    surfaces = scene.collection.children["Room surfaces"]
    box(surfaces, "prop.rug", [-.6, .018, .4], [2.4, .025, 2.2], rug)
    box(surfaces, "prop.table.top", [.45, .86, -1.15], [1.7, .13, .85], wood)
    for i, (x, z) in enumerate([[-.25, -1.46], [1.15, -1.46], [-.25, -.84], [1.15, -.84]]):
        box(surfaces, f"prop.table.leg.{i}", [x, .4, z], [.13, .8, .13], wood)
    box(surfaces, "prop.pillar", [1.4, 1.25, .3], [.44, 2.5, .44], plaster)
    box(surfaces, "prop.pillar.base", [1.4, .09, .3], [.62, .18, .62], stone)
    box(surfaces, "prop.hearth.base", [-2.62, .13, -1.75], [.65, .26, 1.05], stone)
    box(surfaces, "prop.hearth.back", [-2.86, .64, -1.75], [.18, 1.1, 1.05], stone)
    for i, z in enumerate([-2.18, -1.32]):
        box(surfaces, f"prop.hearth.side.{i}", [-2.62, .62, z], [.65, 1.0, .18], stone)
    box(surfaces, "prop.hearth.mantel", [-2.60, 1.15, -1.75], [.85, .14, 1.2], wood)
    box(surfaces, "prop.hearth.log.0", [-2.4, .37, -1.76], [.18, .16, .65], wood)
    box(surfaces, "prop.hearth.log.1", [-2.5, .47, -1.75], [.18, .16, .6], wood)
    box(surfaces, "prop.table.iron-box", [.55, 1.02, -1.2], [.35, .2, .28], iron)
    spotlight(scene, "hearth", [-2.4, .75, -1.75], [.6, .2, 1.2], [1, .68, .40], 600, 30_000, 7, .08)
    spotlight(scene, "window", [3.1, 2.1, -.8], [-1.2, .2, 1.2], [1, .80, .62], 300, 15_000, 8, .13)
    actor = {"position": [-.2, 0, .3], "direction": 4}
    scene["ld_room_actor"] = json.dumps(actor, sort_keys=True)
    scene["ld_room_camera"] = json.dumps({"target": [0, .85, 0], "span": 9, "pitch": 35, "yaw": 45,
                                        "nativeExposure": 2}, sort_keys=True)
    actor_source = (ROOT / "sprites/atlas/pilots/candle/candle-pilot-atlas.json").read_bytes()
    scene["ld_room_actor_sourceSHA256"] = hashlib.sha256(actor_source).hexdigest()
    atlas = json.loads(actor_source)
    frame = next(f for f in atlas["actors"]["hero"] if f["direction"] == 4)
    actor_materials = {}
    actors = scene.collection.children["Reference actors"]
    for part in frame["boxes"]:
        key = tuple(part["colour"])
        if key not in actor_materials:
            actor_materials[key] = material("Reference actor " + str(len(actor_materials)), key, .9)
        q = part["rotation"]
        box(actors, "reference." + part["name"], [part["position"][i] + actor["position"][i] for i in range(3)],
            part["size"], actor_materials[key], Quaternion((q[3], q[0], q[1], q[2])))
    # One shared atlas: unwrap every static surface together. Generated UVs never author collision.
    bpy.ops.object.select_all(action="DESELECT")
    generated = bpy.data.collections["Room generated surfaces"]
    generated.hide_select = False
    objects = [o for o in surfaces.all_objects if o.type == "MESH"]
    for obj in objects:
        obj.hide_select = False
        obj.select_set(True)
        if not obj.data.uv_layers:
            obj.data.uv_layers.new(name="Lightmap")
        obj.data.uv_layers.active.name = "Lightmap"
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.014, scale_to_bounds=True)
    bpy.ops.uv.pack_islands(rotate=True, margin=.014)
    bpy.ops.object.mode_set(mode="OBJECT")
    for obj in objects:
        obj.hide_select = True
        if obj.get("camera_hidden", False):
            obj.visible_camera = False
    generated.hide_select = True
    bpy.ops.object.select_all(action="DESELECT")
    data = bpy.data.cameras.new("Room camera")
    camera = bpy.data.objects.new("Room camera", data)
    scene.collection.objects.link(camera)
    data.type = "ORTHO"
    # Blender ortho_scale is horizontal for a landscape frame; 16:9 gives a 9m vertical span.
    data.ortho_scale = 16
    camera.location = C.transposed() @ Vector([9.5, .85 + math.sqrt(2) * 9.5 * math.tan(math.radians(35)), 9.5])
    target = C.transposed() @ Vector([0, .85, 0])
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 96
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 4
    scene.cycles.glossy_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 1
    scene.view_settings.gamma = 1
    scene.render.film_transparent = False
    scene["ld_source_scope"] = "One-room visual/authoring comparison #337; normal gameplay unchanged"
    forget_local_paths(output)
    bpy.ops.wm.save_as_mainfile(filepath=str(output), check_existing=True)
    print(json.dumps({"created": str(output.relative_to(ROOT)), "staticObjects": len(objects),
                      "referenceObjects": len(actors.objects), "camera": "orthographic 35/45; vertical span 9m"}))


if __name__ == "__main__":
    main()
