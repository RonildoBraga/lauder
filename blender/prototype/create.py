"""Create the original, editable Linux prototype source. Not part of normal export.

Run with Blender --background --factory-startup --python create.py.
The saved .blend, not this initializer, is authoritative for subsequent edits.
All shapes and materials are original Lauder contributions under MIT.
"""

from pathlib import Path
import math
import sys

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
SOURCE = HERE / "prototype.blend"
sys.path.insert(0, str(HERE))
from privacy import clear_browser_paths


def material(name, color, roughness=0.85, pattern=False):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    if pattern:
        nodes = result.node_tree.nodes
        links = result.node_tree.links
        tex = nodes.new("ShaderNodeTexBrick")
        tex.inputs["Color1"].default_value = (*color, 1)
        tex.inputs["Color2"].default_value = (*(v * 0.88 for v in color), 1)
        tex.inputs["Mortar"].default_value = (*(v * 0.65 for v in color), 1)
        tex.inputs["Scale"].default_value = 5
        tex.inputs["Mortar Size"].default_value = 0.012
        links.new(tex.outputs["Color"], shader.inputs["Base Color"])
    return result


def runtime_position(v):
    """Runtime (x, y-up, z) to Blender (x, y, z-up)."""
    return Vector((v[0], -v[2], v[1]))


def box(name, center, size, mat, collection, collider=False, cutaway=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=runtime_position(center))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for existing in list(obj.users_collection):
        existing.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj["visual_id"] = name
    obj["collider"] = collider
    obj["cutaway"] = cutaway
    return obj


def marker(name, position, collection):
    obj = bpy.data.objects.new(name, None)
    collection.objects.link(obj)
    obj.location = runtime_position(position)
    obj.empty_display_type = "CIRCLE"
    obj.empty_display_size = 0.35
    obj["marker"] = name
    return obj


def collection(name):
    result = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(result)
    return result


def actor(name, position, body_material, materials):
    group = collection(name.title())
    group["actor"] = name
    root = marker(name + "_root", position, group)
    root["actor"] = name
    parts = {}
    # Build at origin; local transforms become the actor's editable animation.
    specs = [
        ("body", (0, 1.05, 0), (.5, .6, .28), body_material),
        ("belt", (0, .8, 0), (.52, .09, .3), materials["leather"]),
        ("head", (0, 1.52, 0), (.32, .34, .29), materials["skin"]),
        ("helmet", (0, 1.7, -.01), (.38, .12, .34), materials["steel"]),
        ("left_leg", (-.16, .43, 0), (.18, .63, .2), materials["trousers"]),
        ("right_leg", (.16, .43, 0), (.18, .63, .2), materials["trousers"]),
        ("left_foot", (-.16, .09, .07), (.23, .18, .34), materials["leather"]),
        ("right_foot", (.16, .09, .07), (.23, .18, .34), materials["leather"]),
        ("left_arm", (-.37, 1.05, .03), (.18, .52, .21), body_material),
        ("right_arm", (.37, 1.05, .03), (.18, .52, .21), body_material),
        ("shield", (-.48, .97, .25), (.13, .65, .46), materials["shield"]),
        ("blade", (.47, 1.13, .52), (.08, .08, .85), materials["steel"]),
        ("hilt", (.47, 1.13, .13), (.29, .12, .08), materials["gold"]),
    ]
    for part, center, size, mat in specs:
        obj = box(name + "_" + part, center, size, mat, group)
        obj.parent = root
        parts[part] = obj
    base = {name: (obj.location.copy(), obj.rotation_euler.copy()) for name, obj in parts.items()}
    poses = [(1, "idle", 0), (10, "walk", 0), (14, "walk", 1), (18, "walk", 2),
             (22, "walk", 3), (30, "attack", 0), (35, "attack", 1),
             (40, "attack", 2), (50, "guard", 0)]
    for frame, clip, sample in poses:
        for part, obj in parts.items():
            obj.location = base[part][0]
            obj.rotation_euler = base[part][1]
        if clip == "walk":
            stride = math.sin(sample * math.pi / 2)
            for side, sign in (("left", 1), ("right", -1)):
                for part in (side + "_leg", side + "_foot"):
                    parts[part].location.y -= stride * sign * 0.19
                parts[side + "_arm"].location.y += stride * sign * 0.1
            parts["body"].location.z += .035 * abs(stride)
        elif clip == "attack":
            # Poses visibly distinguish windup, the forward cut, and recovery.
            sword_y = (-.15, .68, .32)[sample]
            sword_height = (1.65, 1.15, .95)[sample]
            for part in ("blade", "hilt"):
                parts[part].location.y = -sword_y
                parts[part].location.z = sword_height
                parts[part].rotation_euler.x = (-.8, .0, .35)[sample]
            parts["right_arm"].location.y = -.22 if sample == 1 else .05
            parts["right_arm"].location.z = 1.2 if sample == 0 else 1.05
        elif clip == "guard":
            parts["shield"].location.x = -.12
            parts["shield"].location.y = -.4
            parts["shield"].rotation_euler.z = math.pi / 2
            parts["left_arm"].location.y = -.22
        for obj in parts.values():
            obj.keyframe_insert("location", frame=frame)
            obj.keyframe_insert("rotation_euler", frame=frame)
    group["clips"] = [{"frame": f, "clip": c, "sample": s} for f, c, s in poses]
    return root


def main():
    if SOURCE.exists() and "--replace" not in sys.argv:
        raise RuntimeError("prototype.blend already exists; normal edits use Blender and export.py. "
                           "Pass --replace only to deliberately regenerate the original fixture.")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for old in list(bpy.data.collections):
        if old.name != "Collection":
            bpy.data.collections.remove(old)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene["schema_version"] = 1
    scene["camera_pitch"] = 35.0
    scene["camera_yaw"] = 45.0
    scene["camera_vertical_size"] = 15.0
    scene["walk_min"] = [-6.0, -5.0]
    scene["walk_max"] = [6.0, 7.0]
    scene["room_min"] = [-3.75, -3.25]
    scene["room_max"] = [3.75, 3.25]
    scene["capture_pixels_per_metre"] = 72

    world = collection("Room")
    markers = collection("Gameplay")
    stone = material("Warm limestone", (.48, .43, .34), pattern=True)
    cap = material("Cut limestone", (.64, .57, .43))
    floor = material("Interior flagstone", (.31, .34, .33), pattern=True)
    yard = material("Yard paving", (.18, .23, .22), pattern=True)
    wood = material("Crate wood", (.35, .21, .11))
    gold = material("Package ochre", (.72, .48, .12))

    box("yard", (0, -.14, 1), (12, .24, 12), yard, world)
    box("room_floor", (0, -.025, 0), (8, .05, 7), floor, world)
    # The physical doorway is a genuine gap, not a hidden solid wall.
    sections = [("north", (0, -3.5), (8.5, .5), False),
                ("west", (-4, 0), (.5, 7), False),
                ("east", (4, 0), (.5, 7), True),
                ("south_left", (-2.65, 3.5), (2.7, .5), True),
                ("south_right", (2.65, 3.5), (2.7, .5), True)]
    for name, (x, z), (w, d), hidden in sections:
        box(name + "_base", (x, .225, z), (w, .45, d), stone, world, True)
        box(name + "_wall", (x, 1.425, z), (w, 1.95, d), stone, world, True, hidden)
        box(name + "_cap", (x, 2.44, z), (w + .06, .08, d + .06), cap, world, False, hidden)
    box("door_left_jamb", (-1.17, .95, 3.5), (.24, 1.9, .68), cap, world, True)
    box("door_right_jamb", (1.17, .95, 3.5), (.24, 1.9, .68), cap, world, True)
    box("door_lintel", (0, 2.08, 3.5), (2.58, .36, .68), cap, world, True, True)
    box("crate", (1.3, .45, .35), (1.35, .9, 1.25), wood, world, True)
    box("crate_band", (1.3, .46, .35), (1.39, .16, 1.29), cap, world)
    box("pillar", (-1.6, .75, .65), (.65, 1.5, .65), stone, world, True)
    box("pillar_cap", (-1.6, 1.53, .65), (.8, .12, .8), cap, world)
    box("package", (-2.3, .18, -1.7), (.5, .36, .4), gold, world)
    box("package_band", (-2.3, .19, -1.7), (.12, .39, .43), cap, world)

    marker("hero_spawn", (0, 0, 5.5), markers)
    marker("enemy_spawn", (1.7, 0, -1.8), markers)
    marker("goal", (-2.3, 0, -1.7), markers)["radius"] = .65
    marker("exit", (0, 0, 5.7), markers)["radius"] = .85
    mats = {"skin": material("Skin", (.57, .38, .23)),
            "leather": material("Leather", (.11, .08, .065)),
            "steel": material("Steel", (.53, .62, .63), .45),
            "trousers": material("Trousers", (.17, .19, .2)),
            "gold": gold,
            "shield": material("Shield", (.24, .28, .27))}
    actor("hero", (0, 0, 5.5), material("Hero teal", (.07, .39, .43)), mats)
    actor("enemy", (1.7, 0, -1.8), material("Enemy red", (.48, .13, .08)), mats)

    lighting = collection("Lighting")
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 2.2
    sun_data.angle = math.radians(15)
    sun = bpy.data.objects.new("Sun", sun_data)
    lighting.objects.link(sun)
    sun.rotation_euler = (math.radians(30), math.radians(-20), math.radians(-25))
    scene.world.color = (.3, .3, .3)
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (.45, .55, .67, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .7
    camera_data = bpy.data.cameras.new("Isometric camera")
    camera = bpy.data.objects.new("Isometric camera", camera_data)
    lighting.objects.link(camera)
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = 15
    pitch, yaw = math.radians(35), math.radians(45)
    camera.location = (20 * math.cos(pitch) * math.sin(yaw),
                       -20 * math.cos(pitch) * math.cos(yaw),
                       20 * math.sin(pitch))
    camera.rotation_euler = (-camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 800
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = "//preview.png"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1
    scene.frame_set(1)
    clear_browser_paths()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)
    print("Saved editable prototype.blend")


if __name__ == "__main__":
    main()
