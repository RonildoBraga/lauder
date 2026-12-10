"""Build the portable desert material library and a separate playable lookdev scene.

Run Blender --background --factory-startup --python blender/library/build.py.
Downloads are deliberately separate: scripts/assets fetch and catalog.json own
third-party provenance. This builder never changes downloaded files or the
canonical prototype. One Blender unit is one metre; image normals are OpenGL.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import sys
import uuid

import bpy
from mathutils import Vector
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE.parent / "prototype"))
from privacy import clear_browser_paths

CATALOGS = {name: str(uuid.uuid5(uuid.NAMESPACE_URL, "lauder/desert/" + name)) for name in
            ("Materials", "Rocks", "Masks", "Lighting")}
MATERIAL_IDS = ("sandstone_cracks", "sand_01", "aerial_sand", "rock_boulder_dry",
                "rusty_metal_04", "hessian_230")


def load_catalog():
    """Return approved asset definitions indexed by ID; paths are repo-relative."""
    return {asset["id"]: asset for asset in json.loads((HERE / "catalog.json").read_text())["assets"]}


def tag_asset(block, category, description, tags):
    block.asset_mark()
    block.asset_data.catalog_id = CATALOGS[category]
    block.asset_data.description = description
    block.asset_data.author = "Lauder contributors" if category == "Masks" else "See source catalog"
    for value in ["Desert", category, *tags]:
        block.asset_data.tags.new(value)
    block.use_fake_user = True


def load_image(path, color_space):
    image = bpy.data.images.load(str(ROOT / path), check_existing=True)
    image.colorspace_settings.name = color_space
    image.filepath = str(ROOT / path)
    return image


def build_material(asset):
    """Create glTF-compatible opaque Principled material from an approved entry."""
    mat = bpy.data.materials.new("DS_" + asset["id"])
    mat.use_nodes = True
    mat.use_backface_culling = True
    mat.diffuse_color = (.48, .37, .24, 1)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = asset.get("metallic", 0)
    shader.inputs["Roughness"].default_value = .8
    shader.location = (350, 120)
    for index, (role, socket) in enumerate((("base_color", "Base Color"),
                                           ("roughness", "Roughness"),
                                           ("metallic", "Metallic"),
                                           ("normal", None))):
        path = asset["maps"].get(role)
        if not path:
            continue
        image = load_image(path, "sRGB" if role == "base_color" else "Non-Color")
        texture = nodes.new("ShaderNodeTexImage")
        texture.name = role
        texture.label = role + " · " + ("sRGB" if role == "base_color" else "linear data")
        texture.image = image
        texture.location = (-450, 280 - index * 270)
        texture.interpolation = "Linear"
        if role == "normal":
            normal = nodes.new("ShaderNodeNormalMap")
            normal.space = "TANGENT"
            normal.inputs["Strength"].default_value = 1
            normal.location = (100, -350)
            links.new(texture.outputs["Color"], normal.inputs["Color"])
            links.new(normal.outputs["Normal"], shader.inputs["Normal"])
        else:
            links.new(texture.outputs["Color"], shader.inputs[socket])
    mat["asset_id"] = asset["id"]
    mat["license"] = asset["license"]
    mat["source_url"] = asset["source_url"]
    mat["physical_size_m"] = asset.get("physical_size_m") or [1, 1]
    mat["normal_convention"] = "OpenGL +Y; tangent space"
    mat["height_usage"] = "Source height map retained; optional authoring reference, not automatic displacement"
    tag_asset(mat, "Materials", asset["name"] + "; CC0 source and exact map hashes in catalog.json",
              [asset["id"], "PBR", "2K", "Metres", "OpenGL normal"])
    mat.asset_data.author = ", ".join(author["name"] for author in asset["authors"])
    return mat


def solid_material(name, color, metallic=0, roughness=.5):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    mat.use_backface_culling = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


def save_mask(name, values, description):
    """Write deterministic original linear-data masks; no external artwork."""
    directory = HERE / "masks"
    directory.mkdir(exist_ok=True)
    height, width = values.shape
    rgba = np.ones((height, width, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(values[:, :, None], 0, 1)
    image = bpy.data.images.new(name, width, height, alpha=True, float_buffer=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(rgba.ravel())
    image.file_format = "PNG"
    image.filepath_raw = str(directory / (name + ".png"))
    image.save()
    image.filepath = str(directory / (name + ".png"))
    group = bpy.data.node_groups.new(name, "ShaderNodeTree")
    group.interface.new_socket(name="Mask", in_out="OUTPUT", socket_type="NodeSocketFloat")
    tex = group.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Linear"
    output = group.nodes.new("NodeGroupOutput")
    output.location = (320, 0)
    group.links.new(tex.outputs["Color"], output.inputs["Mask"])
    group["license"] = "MIT"
    group["creator"] = "Lauder contributors"
    group["physical_size_m"] = [1, 1] if name != "footprint_pair" else [.6, 1.2]
    tag_asset(group, "Masks", description, ["Original", "Linear data", "512px"])
    return {"id": name, "path": "blender/library/masks/" + name + ".png",
            "sha256": hashlib.sha256((directory / (name + ".png")).read_bytes()).hexdigest(),
            "license": "MIT", "creator": "Lauder contributors", "description": description,
            "color_space": "Non-Color", "resolution": [width, height]}


def build_masks():
    y, x = np.mgrid[0:512, 0:512] / 512.0
    # Integer periodic frequencies ensure the erosion/dust tiles meet at edges.
    noise = sum(np.sin(2 * math.pi * (a * x + b * y) + p) * weight
                for a, b, p, weight in [(3, 2, .7, .28), (7, -5, 1.9, .16),
                                       (17, 11, 2.2, .08), (37, -29, .2, .04)])
    erosion = np.clip(.5 + noise + .17 * np.sin(2 * math.pi * (y * 12 + .15 * np.sin(x * 2 * math.pi))), 0, 1)
    dust = np.clip(.52 + noise * .8 + .13 * np.cos(2 * math.pi * (x - y)), 0, 1)
    footprints = np.zeros_like(x)
    for cx, cy, angle in [(.31, .30, -.08), (.68, .70, .1)]:
        dx, dy = x - cx, y - cy
        u, v = dx * math.cos(angle) - dy * math.sin(angle), dx * math.sin(angle) + dy * math.cos(angle)
        sole = np.exp(-((u / .105) ** 6 + (v / .19) ** 8) * 1.4)
        arch = .55 * np.exp(-(((u + .075) / .07) ** 2 + ((v + .005) / .07) ** 2) * 3)
        tread = .66 + .34 * np.clip(np.sin(v * 175), 0, 1)
        footprints = np.maximum(footprints, np.clip(sole - arch, 0, 1) * tread)
    records = [save_mask("erosion", erosion, "Original tileable stratified erosion mask; deterministic procedural pattern."),
               save_mask("dust", dust, "Original tileable dust coverage mask; deterministic procedural pattern."),
               save_mask("footprint_pair", footprints, "Original boot-print pair stamp; 0.6 × 1.2 m; non-tileable.")]
    (HERE / "masks" / "provenance.json").write_text(json.dumps({"generator": "blender/library/build.py", "assets": records}, indent=2) + "\n")


def build_world(asset, preset, outputdir=HERE):
    """Save a sun-clamped derivative and a matching explicit-Sun lighting recipe."""
    original = bpy.data.images.load(str(ROOT / asset["path"]), check_existing=True)
    width, height = original.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    original.pixels.foreach_get(pixels)
    pixels = pixels.reshape(height, width, 4)
    luminance = np.maximum(pixels[:, :, :3] @ np.array([.2126, .7152, .0722]), 1e-6)
    # The source equirectangular sun disk, weighted to ignore ordinary bright cloud.
    ys, xs = np.where(luminance >= luminance.max() * .65)
    weights = luminance[ys, xs]
    u = np.average(xs + .5, weights=weights) / width
    v_bottom = np.average(ys + .5, weights=weights) / height
    phi, theta = (u - .5) * 2 * math.pi, (1 - v_bottom) * math.pi
    # Cycles equirectangular u=-atan2(BlenderY,BlenderX)/(2pi)+.5.
    direction = [math.sin(theta) * math.cos(phi), math.cos(theta),
                 math.sin(theta) * math.sin(phi)]
    pixels[:, :, :3] *= np.minimum(1, 4 / luminance)[:, :, None]
    directory = Path(outputdir) / "environments"
    directory.mkdir(exist_ok=True)
    path = directory / (preset + ".hdr")
    derivative = bpy.data.images.new("DS_environment_" + preset, width, height, float_buffer=True)
    derivative.pixels.foreach_set(pixels.ravel())
    derivative.file_format = "HDR"
    derivative.filepath_raw = str(path)
    derivative.save()
    derivative.filepath = str(path)
    derivative.colorspace_settings.name = "Linear Rec.709"
    world = bpy.data.worlds.new("DS_" + preset)
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    environment = nodes.new("ShaderNodeTexEnvironment")
    environment.image = derivative
    environment.location = (-320, 0)
    strength = .45
    nodes["Background"].inputs["Strength"].default_value = strength
    links.new(environment.outputs["Color"], nodes["Background"].inputs["Color"])
    recipe = {"environment": "environments/" + preset + ".hdr", "rotation_degrees": 0,
              "strength": strength, "exposure": 0, "sun_direction": direction,
              "sun_color": [1, .95, .88] if preset == "clear" else [1, .78, .54],
              "sun_energy": 2.2 if preset == "clear" else 1.8,
              "ambient_clamp": 4, "shadow_extent": 24}
    world["lighting_json"] = json.dumps(recipe)
    world["source_id"] = asset["id"]
    world["derivative"] = "Linear luminance limited to 4; source sun direction retained; explicit sun replaces bright disk"
    tag_asset(world, "Lighting", asset["name"] + "; clamped ambient + separate sun recipe (lighting_json)",
              [asset["id"], preset, "HDRI", "CC0"])
    world.asset_data.author = ", ".join(author["name"] for author in asset["authors"])
    bpy.data.images.remove(original)
    return world, recipe


def move_to(obj, collection):
    for previous in list(obj.users_collection):
        previous.objects.unlink(obj)
    collection.objects.link(obj)


def box_uv(obj, tile_m=1):
    """Planar world-metre UVs baked into UV0; no texture-transform extension."""
    uv = obj.data.uv_layers.active or obj.data.uv_layers.new(name="UVMap")
    for polygon in obj.data.polygons:
        normal = obj.matrix_world.to_3x3() @ polygon.normal
        axis = max(range(3), key=lambda i: abs(normal[i]))
        axes = [(1, 2), (0, 2), (0, 1)][axis]
        for index in polygon.loop_indices:
            position = obj.matrix_world @ obj.data.vertices[obj.data.loops[index].vertex_index].co
            uv.data[index].uv = (position[axes[0]] / tile_m, position[axes[1]] / tile_m)


def apply_material(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    size = mat.get("physical_size_m", [1, 1])
    box_uv(obj, float(size[0]))


def bevel(obj, width=.045, segments=2):
    mod = obj.modifiers.new("Soft eroded edges", "BEVEL")
    mod.width, mod.segments = width, segments
    mod.limit_method = "ANGLE"
    mod = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    mod.keep_sharp = True


def cube(name, location, dimensions, material, collection):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    move_to(obj, collection)
    apply_material(obj, material)
    bevel(obj)
    return obj


def sphere(name, location, radius, material, collection):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=radius, location=location)
    obj = bpy.context.object
    obj.name = name
    move_to(obj, collection)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    tile = float(material.get("physical_size_m", [1])[0])
    for data in obj.data.uv_layers.active.data:
        data.uv.x *= 2 * math.pi * radius / tile
        data.uv.y *= math.pi * radius / tile
    return obj


def build_rocks(asset):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / asset["path"]))
    imported = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in imported if obj.type == "MESH"]
    if not meshes:
        raise RuntimeError("Rock source contains no mesh")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    source = bpy.context.object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    min_z = min(v.co.z for v in source.data.vertices)
    for vertex in source.data.vertices:
        vertex.co.z -= min_z
    source.location = (0, 0, 0)
    source.data.calc_loop_triangles()
    count = len(source.data.loop_triangles)
    rocks = []
    for lod, triangles in enumerate((10000, 3500, 900)):
        obj = source.copy()
        obj.data = source.data.copy()
        bpy.context.scene.collection.objects.link(obj)
        obj.name = "DS_Boulder05_LOD" + str(lod)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("LOD" + str(lod), "DECIMATE")
        mod.ratio = min(1, triangles / count)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.data.calc_loop_triangles()
        obj["triangles"] = len(obj.data.loop_triangles)
        obj["source_asset"] = asset["id"]
        obj["source_url"] = asset["source_url"]
        obj["license"] = "CC0-1.0"
        obj["physical_size_m"] = asset.get("physical_size_m") or list(obj.dimensions)
        obj["lod"] = lod
        obj["derivative"] = "Decimated source; source UVs and normals retained; ground-level origin"
        tag_asset(obj, "Rocks", "Namaqualand Boulder 05 · LOD" + str(lod) + " · CC0 scan derivative",
                  ["Boulder", "Scan derivative", "LOD" + str(lod), "Metres"])
        obj.asset_data.author = ", ".join(author["name"] for author in asset["authors"])
        rocks.append(obj)
    for obj in imported:
        if obj.name in bpy.data.objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    return rocks


def setup_gpu(scene):
    """Select available Cycles compute device locally; never persist preferences."""
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX", "CUDA", "HIP", "ONEAPI", "METAL"):
        try:
            prefs.compute_device_type = backend
            prefs.get_devices()
            devices = [device for device in prefs.devices if device.type == backend]
            if devices:
                for device in prefs.devices:
                    device.use = device.type == backend
                scene.cycles.device = "GPU"
                return backend
        except (TypeError, RuntimeError):
            continue
    raise RuntimeError("No supported Cycles GPU found; use --no-render to build sources without rendering")


def set_lighting(scene, recipe, world):
    scene.world = world
    for obj in list(scene.objects):
        if obj.type == "LIGHT":
            bpy.data.objects.remove(obj, do_unlink=True)
    light = bpy.data.lights.new("DS_Sun", "SUN")
    light.energy = recipe["sun_energy"]
    light.color = recipe["sun_color"]
    light.angle = math.radians(.53)
    sun = bpy.data.objects.new("DS_Sun", light)
    scene.collection.objects.link(sun)
    toward = Vector((recipe["sun_direction"][0], -recipe["sun_direction"][2], recipe["sun_direction"][1]))
    sun.rotation_euler = (-toward).to_track_quat("-Z", "Y").to_euler()
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = recipe["exposure"]
    scene.view_settings.gamma = 1


def set_camera(scene, target=(0, .15, 1), vertical_size=15):
    camera = scene.camera
    if camera is None:
        camera = bpy.data.objects.new("Isometric camera", bpy.data.cameras.new("Isometric camera"))
        scene.collection.objects.link(camera)
    pitch, yaw = math.radians(35), math.radians(45)
    aim = Vector((target[0], -target[2], target[1]))
    offset = Vector((math.cos(pitch) * math.sin(yaw), -math.cos(pitch) * math.cos(yaw), math.sin(pitch))) * 24
    camera.location = aim + offset
    camera.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    # Blender ortho_scale is horizontal at landscape aspect; the game stores vertical.
    camera.data.ortho_scale = vertical_size * 1.6
    scene.camera = camera
    scene["camera_target"] = target
    scene["camera_pitch"], scene["camera_yaw"], scene["camera_vertical_size"] = 35.0, 45.0, vertical_size
    scene.render.resolution_x, scene.render.resolution_y = 1280, 800
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True


def save_source(path):
    # Public sources never retain absolute image paths or UI directory history.
    for image in bpy.data.images:
        if image.filepath:
            resolved = Path(bpy.path.abspath(image.filepath))
            if resolved.is_relative_to(HERE):
                image.filepath = "//" + str(resolved.relative_to(HERE))
    for mat in bpy.data.materials:
        mat.use_backface_culling = True
    clear_browser_paths()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.render.filepath = "//preview.png"
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True, relative_remap=False)


def append_library():
    """Append reusable asset datablocks, retaining relative source image paths."""
    with bpy.data.libraries.load(str(HERE / "catalog.blend"), link=False) as (source, target):
        target.materials = [name for name in source.materials if name.startswith("DS_")]
        target.worlds = [name for name in source.worlds if name.startswith("DS_")]
        target.objects = [name for name in source.objects if name.startswith("DS_Boulder05_LOD")]
        target.node_groups = [name for name in source.node_groups if name in ("erosion", "dust", "footprint_pair")]
    return {key: bpy.data.materials["DS_" + key] for key in MATERIAL_IDS}


def render_asset_previews(library_scene, materials, rocks, worlds, recipes, output):
    """Create genuine GPU-rendered thumbnails, embedded in Asset Browser data."""
    scene = bpy.data.scenes.new("Asset thumbnail stage")
    bpy.context.window.scene = scene
    samples = bpy.data.collections.new("Thumbnail samples")
    scene.collection.children.link(samples)
    subject = sphere("Thumbnail sphere", (0, 0, .6), .6, next(iter(materials.values())), samples)
    set_camera(scene, (0, .55, 0), 2)
    scene.camera.data.ortho_scale = 2
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.film_transparent = True
    scene.cycles.samples = 24
    setup_gpu(scene)
    set_lighting(scene, recipes["clear"], worlds["clear"])

    def capture(block, name):
        filename = output / (name + ".png")
        scene.render.filepath = str(filename)
        bpy.ops.render.render(write_still=True)
        with bpy.context.temp_override(id=block):
            bpy.ops.ed.lib_id_load_custom_preview(filepath=str(filename))

    for key, mat in materials.items():
        subject.data.materials[0] = mat
        capture(mat, key)
    subject.hide_render = True
    for rock in rocks:
        duplicate = rock.copy()
        duplicate.data = rock.data
        scene.collection.objects.link(duplicate)
        duplicate.location = (0, 0, 0)
        capture(rock, rock.name)
        bpy.data.objects.remove(duplicate, do_unlink=True)
    subject.hide_render = False
    grey = solid_material("Thumbnail neutral", (.18, .18, .18))
    subject.data.materials[0] = grey
    for key, world in worlds.items():
        set_lighting(scene, recipes[key], world)
        capture(world, "lighting-" + key)
    for name in ("erosion", "dust", "footprint_pair"):
        with bpy.context.temp_override(id=bpy.data.node_groups[name]):
            bpy.ops.ed.lib_id_load_custom_preview(filepath=str(HERE / "masks" / (name + ".png")))
    bpy.context.window.scene = library_scene
    bpy.data.scenes.remove(scene)
    bpy.data.collections.remove(samples)


def build_library(catalog, render):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "Desert library"
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    materials = {key: build_material(catalog[key]) for key in MATERIAL_IDS}
    build_masks()
    worlds, recipes = {}, {}
    for preset, key in (("clear", "goegap"), ("warm", "the_lost_city")):
        worlds[preset], recipes[preset] = build_world(catalog[key], preset)
    rocks = build_rocks(catalog["namaqualand_boulder_05"])
    samples = bpy.data.collections.new("Library previews")
    scene.collection.children.link(samples)
    for index, mat in enumerate(materials.values()):
        sphere("Sample_" + mat.name, ((index % 3 - 1) * 2, index // 3 * 2, .65), .65, mat, samples)
    for index, rock in enumerate(rocks):
        for group in list(rock.users_collection):
            group.objects.unlink(rock)
        sample = rock.copy()
        sample.data = rock.data
        samples.objects.link(sample)
        sample.name = "LibraryRockPreview_LOD" + str(index)
        sample.asset_clear()
        sample.location = ((index - 1) * 2, 4.2, 0)
    set_lighting(scene, recipes["clear"], worlds["clear"])
    set_camera(scene, (0, .3, -1.5), 7)
    scene["lighting_json"] = json.dumps(recipes)
    scene["default_lighting"] = "clear"
    save_source(HERE / "catalog.blend")
    if render:
        print("Cycles preview backend:", setup_gpu(scene))
        output = ROOT / ".local" / "asset-previews"
        output.mkdir(parents=True, exist_ok=True)
        scene.render.filepath = str(output / "library.png")
        bpy.ops.render.render(write_still=True)
        render_asset_previews(scene, materials, rocks, worlds, recipes, output)
    else:
        scene.cycles.device = "GPU"
    save_source(HERE / "catalog.blend")
    (HERE / "blender_assets.cats.txt").write_text("# Blender Asset Catalog Definition File\nVERSION 1\n\n" +
        "\n".join(f"{value}:Desert/{key}:{key}" for key, value in CATALOGS.items()) + "\n")
    (HERE / "environments" / "provenance.json").write_text(json.dumps({
        "generator": "blender/library/build.py", "method": "Luminance limited to 4 with hue preserved; separate direct sun",
        "presets": {key: {**recipes[key], "source_id": "goegap" if key == "clear" else "the_lost_city",
                           "sha256": hashlib.sha256((HERE / recipes[key]["environment"]).read_bytes()).hexdigest()}
                    for key in recipes}}, indent=2) + "\n")


def prepare_runtime_textures(collection, maximum=1024):
    """Make bounded 8-bit map derivatives without editing any approved original."""
    directory = HERE / "runtime-textures"
    directory.mkdir(exist_ok=True)
    replacements, records, materials = {}, [], {}
    for obj in collection.objects:
        if obj.type != "MESH":
            continue
        # Shared scan mesh data remains shared, but its material is a local derivative.
        for slot in obj.material_slots:
            old = slot.material
            if old is None or old.get("runtime_derivative", False):
                continue
            if old.name in materials:
                slot.material = materials[old.name]
                continue
            mat = old.copy()
            mat.name = old.name + "_runtime"
            mat["runtime_derivative"] = True
            mat.asset_clear()
            mat.use_fake_user = False
            mat.use_backface_culling = True
            materials[old.name] = mat
            slot.material = mat
            if not mat.use_nodes:
                continue
            for node in mat.node_tree.nodes:
                if node.type != "TEX_IMAGE" or node.image is None:
                    continue
                source = node.image
                if source.name in replacements:
                    node.image = replacements[source.name]
                    continue
                source_path = Path(bpy.path.abspath(source.filepath)).resolve()
                # Library append may express paths relative to the currently open prototype.
                if not source_path.exists():
                    raise RuntimeError("Missing source image for runtime derivative: " + str(source_path))
                width, height = source.size
                ratio = min(1, maximum / max(width, height))
                resized = source.copy()
                resized.scale(max(1, round(width * ratio)), max(1, round(height * ratio)))
                new_width, new_height = resized.size
                pixels = np.empty(new_width * new_height * 4, dtype=np.float32)
                resized.pixels.foreach_get(pixels)
                derivative = bpy.data.images.new("Runtime_" + source.name, new_width, new_height, alpha=False, float_buffer=False)
                derivative.colorspace_settings.name = source.colorspace_settings.name
                derivative.pixels.foreach_set(pixels)
                filename = source_path.stem + "_runtime.png"
                derivative.file_format = "PNG"
                derivative.filepath_raw = str(directory / filename)
                derivative.save()
                derivative.filepath = str(directory / filename)
                records.append({"path": "blender/library/runtime-textures/" + filename,
                                "source": str(source_path.relative_to(ROOT)),
                                "source_sha256": hashlib.sha256(source_path.read_bytes()).hexdigest(),
                                "sha256": hashlib.sha256((directory / filename).read_bytes()).hexdigest(),
                                "source_resolution": [width, height], "resolution": [new_width, new_height],
                                "bit_depth": 8, "color_space": source.colorspace_settings.name,
                                "operation": "Blender image resize; 8-bit quantization; source unchanged"})
                bpy.data.images.remove(resized)
                replacements[source.name] = derivative
                node.image = derivative
    (directory / "provenance.json").write_text(json.dumps({"generator": "blender/library/build.py", "assets": records}, indent=2) + "\n")


def build_lookdev(render):
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parent / "prototype" / "prototype.blend"))
    scene = bpy.context.scene
    scene.name = "Desert lookdev · prototype route"
    mats = append_library()
    room = bpy.data.collections["Room"]
    for obj in list(room.objects):
        if obj.type != "MESH":
            continue
        if obj.name == "yard":
            mat = mats["aerial_sand"]
        elif obj.name == "room_floor":
            mat = mats["sand_01"]
        elif obj.name == "crate":
            mat = mats["hessian_230"]
        elif obj.name in ("crate_band", "package_band"):
            mat = mats["rusty_metal_04"]
        elif obj.name == "package":
            continue
        else:
            mat = mats["sandstone_cracks"]
        apply_material(obj, mat)
        if obj.name not in ("yard", "room_floor"):
            bevel(obj, .025)
    # Original path/colliders stay intact. The new arch sits above its lintel.
    for index in range(11):
        angle = math.pi * index / 10
        radius = 1.37
        obj = cube("Portal_voussoir_%02d" % index,
                   (math.cos(angle) * radius, -3.5, 2.22 + math.sin(angle) * radius),
                   (.37, .82, .39), mats["sandstone_cracks"], room)
        obj.rotation_euler.y = angle - math.pi / 2
        obj["cutaway"] = True
        obj["collider"] = False
    for x in (-1.48, 1.48):
        cube("Portal_foot_" + str(x), (x, -3.5, .15), (.65, .9, .3), mats["rock_boulder_dry"], room)
    source = bpy.data.objects["DS_Boulder05_LOD1"]
    for index, (x, y, size, rotation) in enumerate([(-5, -3.2, 1.1, .4), (5, -2.9, .85, 2.2),
                                                 (4.9, 2.5, 1.2, 1.2), (-5, 2, .7, -1)]):
        obj = source.copy()
        obj.data = source.data
        room.objects.link(obj)
        obj.name = "Boulder_variant_" + str(index)
        obj.location = (x, y, 0)
        obj.scale = (size, size * (1 + .07 * index), size * .9)
        obj.rotation_euler.z = rotation
        obj["collider"] = True
        obj["variant_note"] = "Same scan, placement/scale variant; not a separate scanned asset"
        obj.asset_clear()
    # Explicit material/scale witnesses on the exterior side, outside the route.
    grey = solid_material("DS_reference_grey18", (.18, .18, .18), roughness=1)
    chrome = solid_material("DS_reference_chrome", (.8, .8, .8), metallic=1, roughness=.08)
    for index, mat in enumerate([*mats.values(), grey, chrome]):
        x, y = 5.2, -4.9 + index * 1.25
        sphere("Reference_" + mat.name, (x, y, .38), .38, mat, room)
    cube("Reference_one_metre", (-5.1, .2, .5), (1, 1, 1), mats["sandstone_cracks"], room)
    cube("Reference_half_metre", (-5, -1.3, .25), (.5, .5, .5), mats["rusty_metal_04"], room)
    # A draped cloth sample with simple editable curved geometry, standard UVs.
    vertices, faces = [], []
    for j in range(13):
        for i in range(17):
            x, y = i / 16 * 1.25, j / 12 * 1.15
            vertices.append((x + .67, y - .25, .93 + .065 * math.sin(x * 19) - max(0, y - .75) * 1.8))
    for j in range(12):
        for i in range(16):
            a = j * 17 + i
            faces.append((a, a + 1, a + 18, a + 17))
    mesh = bpy.data.meshes.new("Cloth_sample")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Cloth_sample", mesh)
    room.objects.link(obj)
    apply_material(obj, mats["hessian_230"])
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    prepare_runtime_textures(room)
    recipes = {key: json.loads(bpy.data.worlds["DS_" + key]["lighting_json"]) for key in ("clear", "warm")}
    scene["lighting_json"] = json.dumps(recipes)
    scene["default_lighting"] = "warm"
    scene["library_source"] = "blender/library/catalog.json"
    scene["comparison_note"] = "Same geometry, image maps and camera; Cycles/runtime tone and shading differ"
    set_lighting(scene, recipes["warm"], bpy.data.worlds["DS_warm"])
    set_camera(scene)
    scene.frame_set(1)
    save_source(HERE / "lookdev.blend")
    if render:
        print("Cycles lookdev backend:", setup_gpu(scene))
        output = ROOT / ".local" / "asset-previews"
        for key in ("clear", "warm"):
            set_lighting(scene, recipes[key], bpy.data.worlds["DS_" + key])
            scene.render.filepath = str(output / ("lookdev-" + key + ".png"))
            bpy.ops.render.render(write_still=True)
    else:
        scene.cycles.device = "GPU"
    set_lighting(scene, recipes["warm"], bpy.data.worlds["DS_warm"])
    save_source(HERE / "lookdev.blend")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-render", action="store_true", help="Build saved sources without GPU preview renders")
    parser.add_argument("--lookdev-only", action="store_true", help="Rebuild lookdev using an existing catalog.blend")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if not args.lookdev_only:
        build_library(load_catalog(), not args.no_render)
    build_lookdev(not args.no_render)
    print("Built portable catalog.blend and lookdev.blend; original prototype unchanged")


if __name__ == "__main__":
    main()
