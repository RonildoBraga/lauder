"""Export the saved Blender scene directly into the Linux runtime package.

The exporter never calls the game/compiler or regenerates the authored scene.
Each PNG and OBJ pair is captured from the same evaluated Blender geometry.
"""

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import sys
import tempfile
import zlib

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def safe_id(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", value):
        raise ValueError(f"Asset name must start with a letter/digit and contain only letters, digits, '.', '_' or '-': {value!r}")
    return value


def runtime(v):
    return [round(float(v.x), 7), round(float(v.z), 7), round(float(-v.y), 7)]


def png_write(path, width, height, rows):
    """Write RGBA8 rows in top-to-bottom order, with no private image metadata."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    encoded = zlib.compress(b"".join(b"\0" + row for row in rows), 9)
    Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" +
        chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)) +
        chunk(b"IDAT", encoded) + chunk(b"IEND", b""))


def png_read(path):
    """Decode Blender's RGBA8 PNG without an external Python dependency."""
    data = Path(path).read_bytes()
    offset, packed = 8, bytearray()
    width = height = 0
    while offset < len(data):
        size = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        body = data[offset + 8:offset + 8 + size]
        if kind == b"IHDR":
            width, height, bits, color, compression, filtering, interlace = struct.unpack(">IIBBBBB", body)
            if (bits, color, interlace) != (8, 6, 0):
                raise ValueError("Capture must be non-interlaced RGBA8")
        elif kind == b"IDAT":
            packed.extend(body)
        offset += size + 12
    raw = zlib.decompress(packed)
    stride, rows, previous = width * 4, [], bytearray(width * 4)
    for y in range(height):
        start = y * (stride + 1)
        mode = raw[start]
        row = bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            left = row[i - 4] if i >= 4 else 0
            above = previous[i]
            corner = previous[i - 4] if i >= 4 else 0
            if mode == 1:
                predictor = left
            elif mode == 2:
                predictor = above
            elif mode == 3:
                predictor = (left + above) // 2
            elif mode == 4:
                p = left + above - corner
                pa, pb, pc = abs(p - left), abs(p - above), abs(p - corner)
                predictor = left if pa <= pb and pa <= pc else above if pb <= pc else corner
            elif mode == 0:
                predictor = 0
            else:
                raise ValueError("Unexpected PNG filter")
            row[i] = (row[i] + predictor) & 255
        rows.append(row)
        previous = row
    return width, height, rows


def evaluated_triangles(objects):
    graph = bpy.context.evaluated_depsgraph_get()
    triangles = []
    for source in objects:
        obj = source.evaluated_get(graph)
        mesh = obj.to_mesh()
        mesh.calc_loop_triangles()
        for tri in mesh.loop_triangles:
            triangles.append([obj.matrix_world @ mesh.vertices[i].co for i in tri.vertices])
        obj.to_mesh_clear()
    if not triangles:
        raise ValueError("Visual has no triangles")
    return triangles


def capture(name, objects, output, scratch, scene, pixel_scale, fixed_size=None, render=True):
    triangles = evaluated_triangles(objects)
    vertices = [vertex for tri in triangles for vertex in tri]
    camera = scene.camera
    basis = camera.rotation_euler.to_matrix()
    right, up, backward = (basis.col[i] for i in range(3))
    xs = [vertex.dot(right) for vertex in vertices]
    ys = [vertex.dot(up) for vertex in vertices]
    zs = [vertex.dot(backward) for vertex in vertices]
    center_x, center_y = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    span = max(max(xs) - min(xs), max(ys) - min(ys)) + .12
    size = fixed_size or min(1024, max(64, 2 ** math.ceil(math.log2(span * pixel_scale))))
    camera.data.ortho_scale = span
    camera.location = right * center_x + up * center_y + backward * (max(zs) + 20)
    camera.data.clip_start = .01
    camera.data.clip_end = 100
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    selected = set(objects)
    for obj in scene.objects:
        if obj.type == "MESH":
            obj.hide_render = obj not in selected
    scene.render.filepath = str(scratch / (name + ".png"))
    bpy.context.view_layer.update()
    if render:
        bpy.ops.render.render(write_still=True)
    # Evaluate UVs with the exact capture camera; crops never recenter geometry.
    points, uvs = [], []
    for tri in triangles:
        for vertex in tri:
            uv = world_to_camera_view(scene, camera, vertex)
            if not (-.00001 <= uv.x <= 1.00001 and -.00001 <= uv.y <= 1.00001):
                raise ValueError("Camera does not contain capture geometry")
            points.append(runtime(vertex))
            uvs.append([float(uv.x), float(uv.y)])
    return {"name": name, "points": points, "uvs": uvs,
            "image": scratch / (name + ".png"), "size": size,
            "camera": {"position": runtime(camera.location), "span": span}}


def write_obj(path, capture, offset=(0, 0), atlas=(1, 1), tile=(1, 1)):
    width, height = atlas
    lines = ["# Lauder original capture mesh; y-up, metres; image supplies baked colour"]
    lines += ["v " + " ".join(f"{v:.7f}" for v in point) for point in capture["points"]]
    # OBJ V grows bottom-up. PNG atlas offsets grow top-down.
    for u, v in capture["uvs"]:
        lines.append(f"vt {(offset[0] + u * tile[0]) / width:.9f} "
                     f"{1 - (offset[1] + (1 - v) * tile[1]) / height:.9f}")
    for i in range(0, len(capture["points"]), 3):
        a, b, c = capture["points"][i:i + 3]
        ab = [b[j] - a[j] for j in range(3)]
        ac = [c[j] - a[j] for j in range(3)]
        normal = [ab[1] * ac[2] - ab[2] * ac[1],
                  ab[2] * ac[0] - ab[0] * ac[2],
                  ab[0] * ac[1] - ab[1] * ac[0]]
        length = math.sqrt(sum(value * value for value in normal))
        if length < 1e-12:
            raise ValueError("Capture mesh contains a degenerate triangle")
        lines.append("vn " + " ".join(f"{value / length:.9f}" for value in normal))
    for i in range(0, len(capture["points"]), 3):
        lines.append("f " + " ".join(f"{j + 1}/{j + 1}/{i // 3 + 1}" for j in range(i, i + 3)))
    Path(path).write_text("\n".join(lines) + "\n")


def actor_pose(root, frame, heading):
    if root.parent is not None or root.constraints or root.animation_data is not None:
        raise ValueError("Actor roots are placement anchors; animate their child meshes, not the root")
    bpy.context.scene.frame_set(frame)
    root.location = (0, 0, 0)
    root.rotation_mode = "XYZ"
    root.rotation_euler = (0, 0, math.radians(heading * 45))
    bpy.context.view_layer.update()


def pack_actor(name, captures, output):
    tile_size, columns = 128, 8
    width = tile_size * columns
    height = tile_size * math.ceil(len(captures) / columns)
    rows = [bytearray(width * 4) for _ in range(height)]
    frames = []
    for index, (entry, cap) in enumerate(captures):
        x, y = index % columns * tile_size, index // columns * tile_size
        iw, ih, image_rows = png_read(cap["image"])
        if iw != tile_size or ih != tile_size:
            raise ValueError("Actor capture has wrong size")
        for row_index, row in enumerate(image_rows):
            rows[y + row_index][x * 4:(x + tile_size) * 4] = row
        mesh_path = "meshes/" + cap["name"] + ".obj"
        write_obj(output / mesh_path, cap, (x, y), (width, height), (tile_size, tile_size))
        frames.append({**entry, "mesh": mesh_path, "texture": "textures/" + name + ".png",
                       "capture": cap["camera"], "atlas_rect": [x, y, tile_size, tile_size]})
    png_write(output / "textures" / (name + ".png"), width, height, rows)
    return {"frames": frames, "atlas_size": [width, height]}


def export(output, geometry_only=False):
    scene = bpy.context.scene
    if int(scene.get("schema_version", 0)) != 1:
        raise ValueError("Expected a saved Lauder prototype scene, schema 1")
    if scene.camera is None or scene.camera.data.type != "ORTHO":
        raise ValueError("The saved source requires its orthographic camera")
    output.mkdir(parents=True, exist_ok=True)
    (output / "meshes").mkdir(exist_ok=True)
    (output / "textures").mkdir(exist_ok=True)
    source = Path(bpy.data.filepath)
    scene.frame_set(1)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.use_denoising = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.film_transparent = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1
    pitch, yaw = float(scene["camera_pitch"]), float(scene["camera_yaw"])
    # Camera orientation is a source property. Every capture inherits it exactly.
    p, y = math.radians(pitch), math.radians(yaw)
    backward = Vector((math.cos(p) * math.sin(y), -math.cos(p) * math.cos(y), math.sin(p)))
    scene.camera.rotation_euler = (-backward).to_track_quat("-Z", "Y").to_euler()
    objects = sorted(bpy.data.collections["Room"].objects, key=lambda obj: obj.name)
    for obj in objects:
        safe_id(obj.name)
    markers = {obj["marker"]: obj for obj in bpy.data.collections["Gameplay"].objects}
    package = {"version": 1, "generator": "lauder-blender-prototype-v1",
        "camera": {"pitch": pitch, "yaw": yaw, "vertical_size": float(scene["camera_vertical_size"])},
        "bounds": {"min": list(scene["walk_min"]), "max": list(scene["walk_max"])},
        "room_bounds": {"min": list(scene["room_min"]), "max": list(scene["room_max"])},
        "spawns": {name: runtime(markers[name + "_spawn"].matrix_world.translation)
                   for name in ("hero", "enemy")},
        "goal": {"position": runtime(markers["goal"].matrix_world.translation),
                 "radius": float(markers["goal"]["radius"])},
        "exit": {"position": runtime(markers["exit"].matrix_world.translation),
                 "radius": float(markers["exit"]["radius"])},
        "colliders": [], "visuals": [], "actors": {},
        "source": {"file": "blender/prototype/prototype.blend", "sha256": digest(source),
                   "exporter_sha256": digest(__file__), "blender": bpy.app.version_string,
                   "license": "MIT", "creator": "Lauder contributors"}}
    for obj in objects:
        if obj.type != "MESH":
            continue
        if obj.get("collider", False):
            vertices = [runtime(v) for tri in evaluated_triangles([obj]) for v in tri]
            package["colliders"].append({"id": obj.name,
                "min": [min(v[i] for v in vertices) for i in range(3)],
                "max": [max(v[i] for v in vertices) for i in range(3)]})
    if geometry_only:
        package["geometry_only"] = True
        for obj in objects:
            if obj.type != "MESH":
                continue
            cap = capture(obj.name, [obj], output, output, scene,
                          int(scene["capture_pixels_per_metre"]), render=False)
            mesh = "meshes/" + obj.name + ".obj"
            write_obj(output / mesh, cap)
            package["visuals"].append({"id": obj.name, "mesh": mesh,
                "position": [0, 0, 0], "cutaway": bool(obj.get("cutaway", False)),
                "capture": cap["camera"]})
        package["files"] = {str(path.relative_to(output)): digest(path)
            for path in sorted(output.rglob("*")) if path.is_file() and path.name != "level.json"}
        (output / "level.json").write_text(json.dumps(package, indent=2) + "\n")
        return
    with tempfile.TemporaryDirectory(prefix="lauder-capture-") as directory:
        scratch = Path(directory)
        for obj in objects:
            if obj.type != "MESH":
                continue
            cap = capture(obj.name, [obj], output, scratch, scene, int(scene["capture_pixels_per_metre"]))
            mesh, texture = "meshes/" + obj.name + ".obj", "textures/" + obj.name + ".png"
            write_obj(output / mesh, cap)
            iw, ih, rows = png_read(cap["image"])
            png_write(output / texture, iw, ih, rows)
            package["visuals"].append({"id": obj.name, "mesh": mesh, "texture": texture,
                "position": [0, 0, 0], "cutaway": bool(obj.get("cutaway", False)),
                "capture": cap["camera"], "image_size": [iw, ih]})
        for name in ("hero", "enemy"):
            group = bpy.data.collections[name.title()]
            root = next(obj for obj in group.objects if obj.get("actor") == name)
            actor_objects = sorted((obj for obj in group.objects if obj.type == "MESH"), key=lambda obj: obj.name)
            captures = []
            for clip_spec in group["clips"]:
                for heading in range(8):
                    actor_pose(root, int(clip_spec["frame"]), heading)
                    entry = {"clip": safe_id(str(clip_spec["clip"])), "sample": int(clip_spec["sample"]), "heading": heading}
                    frame_name = f"{name}-{entry['clip']}-{heading}-{entry['sample']}"
                    cap = capture(frame_name, actor_objects, output, scratch, scene, 48, fixed_size=128)
                    captures.append((entry, cap))
            package["actors"][name] = pack_actor(name, captures, output)
    package["files"] = {str(path.relative_to(output)): digest(path)
        for path in sorted(output.rglob("*")) if path.is_file() and path.name != "level.json"}
    (output / "level.json").write_text(json.dumps(package, indent=2) + "\n")
    print(f"Exported {len(package['visuals'])} visuals and "
          f"{sum(len(a['frames']) for a in package['actors'].values())} actor frames")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=HERE / "prototype.blend")
    parser.add_argument("--output", type=Path, default=ROOT / "assets" / "prototype")
    parser.add_argument("--geometry-only", action="store_true", help="Fast authoring/geometry test; not playable output")
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = parser.parse_args(arguments)
    if args.output.is_symlink():
        raise ValueError("Output must be a real generated directory, not a symlink")
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        previous_manifest = output / "level.json"
        if not previous_manifest.is_file():
            raise ValueError("Output is not a generated Lauder package; use a fresh directory")
        previous = json.loads(previous_manifest.read_text())
        if (previous.get("source", {}).get("file") != "blender/prototype/prototype.blend"
                or previous.get("generator") != "lauder-blender-prototype-v1"):
            raise ValueError("Refusing to replace an unrelated output directory")
        expected = set(previous.get("files", {})) | {"level.json"}
        actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
        if actual != expected:
            raise ValueError("Output contains untracked files; use a fresh directory")
        if any(path.is_symlink() for path in output.rglob("*")):
            raise ValueError("Output contains symlinks; use a fresh directory")
        expected_dirs = {"meshes", "textures"} | {
            str(Path(path).parent) for path in expected if Path(path).parent != Path(".")}
        actual_dirs = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_dir()}
        if not actual_dirs <= expected_dirs:
            raise ValueError("Output contains unrelated directories; use a fresh directory")
    bpy.ops.wm.open_mainfile(filepath=str(args.source.resolve()))
    output.parent.mkdir(parents=True, exist_ok=True)
    # Publish only a completed package. Failed captures leave the previous
    # playable export intact; only known generated files can be replaced.
    with tempfile.TemporaryDirectory(prefix=".lauder-export-", dir=output.parent) as directory:
        staged = Path(directory) / "package"
        export(staged, args.geometry_only)
        previous = Path(directory) / "previous"
        if output.exists():
            os.replace(output, previous)
        try:
            os.replace(staged, output)
        except BaseException:
            if previous.exists():
                os.replace(previous, output)
            raise


if __name__ == "__main__":
    main()
