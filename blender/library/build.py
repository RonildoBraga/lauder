"""Build the reusable desert Asset Browser catalog and optional GPU previews.

Run Blender --background --factory-startup --python blender/library/build.py.
scripts/assets and catalog.json own intake. The builder reads approved sources
without changing them or opening the game scene.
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
sys.path.insert(0, str(HERE.parent))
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


def set_camera(scene, target, vertical_size):
    camera = scene.camera
    if camera is None:
        camera = bpy.data.objects.new("Catalog preview", bpy.data.cameras.new("Catalog preview"))
        scene.collection.objects.link(camera)
    pitch, yaw = math.radians(35), math.radians(45)
    aim = Vector((target[0], -target[2], target[1]))
    offset = Vector((math.cos(pitch) * math.sin(yaw), -math.cos(pitch) * math.cos(yaw), math.sin(pitch))) * 24
    camera.location = aim + offset
    camera.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    # Convert vertical framing to the width of the 16:10 catalog preview.
    camera.data.ortho_scale = vertical_size * 1.6
    scene.camera = camera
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
                # Packed glTF textures keep their own source paths. Clear the
                # old contents of both fixed-size buffers before shortening.
                relative = "//" + str(resolved.relative_to(HERE))
                image.filepath_raw = "_" * 1100
                image.filepath_raw = relative
                for packed in image.packed_files:
                    packed.filepath = "_" * 1100
                    packed.filepath = relative
    for mat in bpy.data.materials:
        mat.use_backface_culling = True
    clear_browser_paths()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.scene.render.filepath = "//preview.png"
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True, relative_remap=False)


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


def prepare_runtime_textures(catalog, maximum=1024):
    """Derive bounded PNG maps directly from the approved material and rock files."""
    directory = HERE / "runtime-textures"
    directory.mkdir(exist_ok=True)
    records = []
    for asset in catalog.values():
        for entry in asset["files"]:
            if entry["role"] not in {"base_color", "normal", "roughness", "metallic", "arm"}:
                continue
            path = ROOT / entry["path"]
            source = load_image(entry["path"], entry["color_space"])
            width, height = source.size
            ratio = min(1, maximum / max(width, height))
            resized = source.copy()
            resized.scale(max(1, round(width * ratio)), max(1, round(height * ratio)))
            new_width, new_height = resized.size
            pixels = np.empty(new_width * new_height * 4, dtype=np.float32)
            resized.pixels.foreach_get(pixels)
            derivative = bpy.data.images.new("Runtime_" + source.name, new_width, new_height,
                                             alpha=False, float_buffer=False)
            derivative.colorspace_settings.name = source.colorspace_settings.name
            derivative.pixels.foreach_set(pixels)
            output = directory / (path.stem + "_runtime.png")
            derivative.file_format = "PNG"
            derivative.filepath_raw = str(output)
            derivative.save()
            records.append({"path": str(output.relative_to(ROOT)), "source": entry["path"],
                            "source_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                            "sha256": hashlib.sha256(output.read_bytes()).hexdigest(),
                            "source_resolution": [width, height], "resolution": [new_width, new_height],
                            "bit_depth": 8, "color_space": source.colorspace_settings.name,
                            "operation": "Blender image resize; 8-bit quantization; source unchanged"})
            bpy.data.images.remove(resized)
            bpy.data.images.remove(derivative)
    (directory / "provenance.json").write_text(json.dumps({
        "generator": "blender/library/build.py", "assets": records}, indent=2) + "\n")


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
    prepare_runtime_textures(catalog)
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


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-render", action="store_true", help="Build saved sources without GPU preview renders")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    build_library(load_catalog(), not args.no_render)
    print("Built portable catalog.blend")


if __name__ == "__main__":
    main()
