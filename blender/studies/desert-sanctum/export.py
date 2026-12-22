"""Export The Buried Gate directly from the saved scene into a staged game package."""

import argparse
import hashlib
from itertools import product
from math import atan, ceil, cos, degrees, floor, pi
import json
import os
from pathlib import Path
import shutil
import struct
import sys
import tempfile

import bpy

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
LIBRARY = ROOT / "blender/library"
GENERATOR = "lauder-buried-gate-v5"


def read_glb(path):
    """Check the actual interchange contract, rather than trusting export options."""
    data = path.read_bytes()
    if len(data) < 20 or struct.unpack_from("<III", data) != (0x46546C67, 2, len(data)):
        raise ValueError("Invalid generated GLB header")
    length, kind = struct.unpack_from("<II", data, 12)
    if kind != 0x4E4F534A or length > len(data) - 20:
        raise ValueError("Invalid generated GLB JSON chunk")
    document = json.loads(data[20:20 + length])
    offset, binary = 20 + length, None
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("Truncated GLB chunk")
        size, tag = struct.unpack_from("<II", data, offset)
        offset += 8
        if size % 4 or size > len(data) - offset or tag != 0x004E4942 or binary is not None:
            raise ValueError("Invalid GLB binary chunk")
        binary = data[offset:offset + size]
        offset += size
    buffers = document.get("buffers", [])
    if binary is None or len(buffers) != 1 or not 0 < buffers[0].get("byteLength", 0) <= len(binary):
        raise ValueError("GLB must have one complete embedded binary buffer")
    views = document.get("bufferViews", [])
    for view in views:
        start, size = view.get("byteOffset", 0), view.get("byteLength", 0)
        if view.get("buffer") != 0 or start < 0 or size <= 0 or start + size > buffers[0]["byteLength"]:
            raise ValueError("GLB buffer view escapes the binary buffer")
    # Only the core metallic/roughness contract is supported in the game.
    if document.get("extensionsRequired") or document.get("extensionsUsed"):
        raise ValueError(f"Unsupported material extension: {document.get('extensionsUsed')}")
    if document.get("animations") or document.get("skins"):
        raise ValueError("Static GLBs must not contain animation or skinning")
    for item in document.get("buffers", []):
        if "uri" in item:
            raise ValueError("GLB buffers must be embedded")
    for item in document.get("images", []):
        if "uri" in item or item.get("mimeType") not in ("image/png", "image/jpeg"):
            raise ValueError("GLB images must be embedded PNG or JPEG")
        if not isinstance(item.get("bufferView"), int) or not 0 <= item["bufferView"] < len(views):
            raise ValueError("GLB image needs an embedded buffer view")
    for mesh in document.get("meshes", []):
        for primitive in mesh["primitives"]:
            if primitive.get("mode", 4) != 4:
                raise ValueError("Only triangular GLB meshes are supported")
            if not {"POSITION", "NORMAL", "TEXCOORD_0", "TANGENT"} <= primitive["attributes"].keys():
                raise ValueError("Every GLB primitive needs position, normal, UV0 and tangents")
    for material in document.get("materials", []):
        if material.get("alphaMode", "OPAQUE") != "OPAQUE":
            raise ValueError("Only opaque GLB materials are supported")
        if material.get("doubleSided", False):
            raise ValueError("Two-sided GLB materials are unsupported. Enable backface culling in Blender.")
        if "emissiveTexture" in material or any(material.get("emissiveFactor", [])):
            raise ValueError("Emissive GLB materials are unsupported. Remove emission in Blender.")
    return document


def safe_environment(base, relative):
    path = Path(relative)
    if path.is_absolute() or ".." in path.parts or path.suffix != ".hdr":
        raise ValueError("Environment must be a relative HDR path within the library")
    source = base / path
    if source.is_symlink() or not source.is_file() or not source.resolve().is_relative_to(base.resolve()):
        raise ValueError("Environment is missing or escapes the library")
    return source


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def runtime(point):
    x, y, z = point
    return [round(x, 5), round(z, 5), round(-y, 5)]


def camera_view(scene):
    """Read the evaluated view, including Blender's sensor fit and render aspect."""
    from mathutils import Vector

    if not scene.camera or scene.camera.data.type != "PERSP":
        raise ValueError("Expected a perspective camera")
    cam = scene.camera.evaluated_get(bpy.context.evaluated_depsgraph_get())
    if cam.data.shift_x or cam.data.shift_y:
        raise ValueError("Unsupported camera lens shift")
    orientation = cam.matrix_world.to_quaternion()
    right = orientation @ Vector((1, 0, 0))
    up = orientation @ Vector((0, 1, 0))
    if abs(right.z) > .0001 or up.z < .0001:
        raise ValueError("Expected an upright camera without roll")
    distance = cam.get("focus_distance", 0)
    if distance <= 0:
        raise ValueError("Expected a positive camera focus_distance")
    position = cam.matrix_world.translation
    target = position + orientation @ Vector((0, 0, -distance))
    if position.z <= target.z or position.y >= target.y:
        raise ValueError("The gate camera must look down and towards the arch")
    # A corner of the unshifted frame spans half the field of view.
    x, y, z = cam.data.view_frame(scene=scene)[0]
    return {"projection": "perspective", "position": runtime(position), "target": runtime(target),
            "aspect": abs(x / y), "vertical_fov": round(degrees(2 * atan(abs(y / z))), 5)}


def placement(scene):
    from mathutils import Vector
    markers = {}
    colliders = []
    spawns = {}
    for obj in sorted(scene.objects, key=lambda o: o.name):
        if "actor" in obj:
            if obj["actor"] in spawns:
                raise ValueError("Duplicate actor placement")
            spawns[obj["actor"]] = runtime(obj.matrix_world.translation)
        role = obj.get("game_marker")
        if not role:
            continue
        if role in ("vault", "bounds", "collision"):
            if obj.empty_display_type != "CUBE" or obj.empty_display_size != 1:
                raise ValueError(f"Expected a unit cube marker: {obj.name}")
            corners = [runtime(obj.matrix_world @ Vector(p)) for p in product((-1, 1), repeat=3)]
            value = {"id": obj.name, "min": list(map(min, zip(*corners))),
                     "max": list(map(max, zip(*corners)))}
            if any(a >= b for a, b in zip(value["min"], value["max"])):
                raise ValueError(f"Empty bounds on {obj.name}")
            if role == "collision":
                colliders.append(value)
                continue
        elif role in ("goal", "exit"):
            if obj.empty_display_size <= 0:
                raise ValueError(f"Invalid {role} radius")
            value = {"position": runtime(obj.matrix_world.translation),
                     "radius": round(obj.empty_display_size, 5)}
        else:
            raise ValueError(f"Unknown game marker {role}")
        if role in markers:
            raise ValueError(f"Duplicate {role} marker")
        markers[role] = value
    if set(markers) != {"vault", "bounds", "goal", "exit"} or not colliders:
        raise ValueError("Expected bounds, vault, goal, exit and collision markers")
    if set(spawns) != {"hero", "enemy"}:
        raise ValueError("Missing actor placement")
    if spawns["hero"][2] <= markers["goal"]["position"][2]:
        raise ValueError("The camera track needs the package ahead of the traveller")
    markers["room_bounds"] = markers.pop("vault")
    return dict(markers, spawns=spawns, colliders=colliders, camera=camera_view(scene))


def terrain(scene, bounds, graph):
    """Trace just the walkable surfaces before reducing the visual meshes."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    import numpy as np

    x0, _, z0 = bounds["min"]
    x1, _, z1 = bounds["max"]
    step = .1
    cols, rows = ceil((x1 - x0) / step) + 1, ceil((z1 - z0) / step) + 1
    if max(cols, rows) > 1024:
        raise ValueError("Terrain exceeds grid limits")
    heights = np.full((rows, cols), -np.inf)
    for obj in scene.objects:
        if not obj.get("ground"):
            continue
        world = obj.matrix_world
        inverse = world.inverted()
        down = inverse.to_3x3() @ Vector((0, 0, -1))
        tree = BVHTree.FromObject(obj, graph)
        xs, _, zs = zip(*(runtime(world @ Vector(p)) for p in obj.bound_box))
        for j in range(max(0, floor((min(zs)-z0)/step)), min(rows, ceil((max(zs)-z0)/step)+1)):
            for i in range(max(0, floor((min(xs)-x0)/step)), min(cols, ceil((max(xs)-x0)/step)+1)):
                ray = inverse @ Vector((x0 + i * step, -z0 - j * step, 30))
                hit = tree.ray_cast(ray, down)[0]
                if hit is not None:
                    heights[j, i] = max(heights[j, i], (world @ hit).z)
    if not np.isfinite(heights).all():
        raise ValueError("Missing ground beneath playable bounds")
    # Bridge narrow gaps between pavers under a character's feet.
    padded = np.pad(heights, 1, mode="edge")
    support = np.lib.stride_tricks.sliding_window_view(padded, (3, 3)).max(axis=(2, 3))
    heights = np.maximum(heights, support - .03)
    return {"origin": [x0, z0], "step": step, "columns": cols, "rows": rows,
            "heights": np.round(heights.ravel(), 5).tolist()}


def lights(scene):
    """Extract the authored point and spot lights selected for game rendering."""
    from mathutils import Vector
    for obj in sorted(scene.objects, key=lambda o: o.name):
        if not obj.get("game_light"):
            continue
        light = obj.data
        point = light.type == "POINT"
        if not point and light.type != "SPOT":
            raise ValueError(f"Expected a point or spot light on {obj.name}")
        outer = -1 if point else cos(light.spot_size / 2)
        inner = -1 if point else outer + max(.0001, light.spot_blend * (1 - outer))
        yield {"position": runtime(obj.matrix_world.translation),
               "axis": runtime(obj.matrix_world.to_quaternion() @ Vector((0, 0, -1))),
               "energy": [round(c * light.energy / (4 * pi), 5) for c in light.color],
               "outer": outer, "inner": min(inner, 1)}


def export(output, source, source_hash):
    sys.path.insert(0, str(HERE))
    import actors
    import geometry

    scene = bpy.context.scene
    scene.frame_set(1)
    package = placement(scene)
    lighting = json.loads(scene["lighting_json"])
    if set(lighting) != {"clear", "warm"} or scene["default_lighting"] not in lighting:
        raise ValueError("Expected clear and warm lighting presets")
    package["lights"] = list(lights(scene))
    if len(package["lights"]) > 12:
        raise ValueError("At most 12 game lights are supported")
    package.update(version=5, generator=GENERATOR, lighting=lighting,
                   default_lighting=scene["default_lighting"], visuals=[])
    groups = {name: [] for name in ("sand", "cliff", "gate", "approach", "sun", "moon", "standards", "fire", "package")}
    for obj in sorted(scene.objects, key=lambda o: o.name):
        if "game_group" in obj:
            obj.hide_set(False)
            groups[obj["game_group"]].append(obj)
    if any(not obj.parent or obj.parent.get("game_marker") != "goal" for obj in groups["package"]):
        raise ValueError("Package geometry must follow the goal marker")
    graph = bpy.context.evaluated_depsgraph_get()
    grid = package["terrain"] = terrain(scene, package["bounds"], graph)
    for marker in [*package["spawns"].values(), package["goal"]["position"], package["exit"]["position"]]:
        x, _, z = marker
        i = round((x - grid["origin"][0]) / grid["step"])
        j = round((z - grid["origin"][1]) / grid["step"])
        if not (0 <= i < grid["columns"] and 0 <= j < grid["rows"]):
            raise ValueError("Game marker outside the pass")
        marker[1] = grid["heights"][j * grid["columns"] + i]
    (output / "meshes").mkdir(parents=True)
    for name, members in groups.items():
        mesh = "meshes/" + name + ".glb"
        geometry.write_glb(members, output / mesh, graph, LIBRARY, package["bounds"])
        read_glb(output / mesh)
        position = [0, 0, 0]
        if name == "package":
            position[1] = package["goal"]["position"][1] - members[0].parent.matrix_world.translation.z
        package["visuals"].append({"id": name, "mesh": mesh, "position": position})
    package["actors"] = actors.export(output)
    for settings in lighting.values():
        environment = safe_environment(LIBRARY, settings["environment"])
        with environment.open("rb") as stream:
            if stream.readline(32).strip() not in (b"#?RADIANCE", b"#?RGBE"):
                raise ValueError(f"Missing HDR data for {environment.name}. Check Git LFS.")
        target = output / settings["environment"]
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(environment, target)
    package["source"] = {
        "file": str(source.relative_to(ROOT)) if source.is_relative_to(ROOT) else source.name, "sha256": source_hash,
        "exporter_sha256": digest(__file__), "blender": bpy.app.version_string,
        "actors_sha256": digest(HERE / "actors.py"), "geometry_sha256": digest(HERE / "geometry.py"),
        "license": "MIT original geometry; CC0-1.0 head base, materials and lighting",
        "creator": "Lauder contributors and credited asset authors",
        "catalog": "blender/library/catalog.json", "catalog_sha256": digest(LIBRARY / "catalog.json"),
        "materials": "glTF 2.0 opaque metallic/roughness; sRGB colour, linear data, OpenGL tangent normals",
    }
    package["files"] = {str(path.relative_to(output)): digest(path)
                        for path in sorted(output.rglob("*")) if path.is_file()}
    (output / "level.json").write_text(json.dumps(package, indent=2, allow_nan=False) + "\n")
    print("Exported The Buried Gate, two actors and two HDR lighting presets")


def validate_output(output):
    if output.is_symlink():
        raise ValueError("Output must not be a symlink")
    if not output.exists() or not any(output.iterdir()):
        return
    manifest = output / "level.json"
    if not manifest.is_file() or manifest.is_symlink():
        raise ValueError("Output is not a generated material package; use a fresh directory")
    package = json.loads(manifest.read_text())
    # Permit a staged upgrade of a previously generated gate package.
    if (package.get("generator"), package.get("version")) not in (
            (GENERATOR, 5), ("lauder-buried-gate-v4", 4)):
        raise ValueError("Refusing to replace an unrelated output package")
    expected = set(package.get("files", {})) | {"level.json"}
    actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
    if expected != actual or any(path.is_symlink() for path in output.rglob("*")):
        raise ValueError("Output contains unrelated files or symlinks")
    directories = {str(parent) for name in expected for parent in Path(name).parents if parent != Path(".")}
    if any(str(path.relative_to(output)) not in directories for path in output.rglob("*") if path.is_dir()):
        raise ValueError("Output contains unrelated directories")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE / "the-buried-gate.blend")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/buried-gate")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    validate_output(args.output)
    source, output = args.source.resolve(), args.output.resolve()
    source_hash = digest(source)
    bpy.ops.wm.open_mainfile(filepath=str(source), use_scripts=False)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".lauder-material-export-", dir=output.parent) as directory:
        staged = Path(directory) / "package"
        export(staged, source, source_hash)
        if digest(source) != source_hash:
            raise ValueError("Source changed during export; previous package preserved")
        validate_output(output)
        previous = Path(directory) / "previous"
        if output.exists():
            os.replace(output, previous)
        try:
            validate_output(previous)
            os.replace(staged, output)
        except BaseException:
            if previous.exists():
                os.replace(previous, output)
            raise


if __name__ == "__main__":
    main()
