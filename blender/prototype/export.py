"""Export the saved Blender scene as directly lit 3D geometry.

The game/compiler and Blender renderer are never launched. Opaque material
viewport colours, evaluated triangles and corner normals are the supported
material contract; arbitrary Blender shader graphs are not translated.
"""

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import sys
import tempfile

import bpy


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GENERATOR = "lauder-blender-prototype-v2"
CLIPS = {"idle": 1, "walk": 4, "attack": 3, "guard": 1}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def safe_id(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", value):
        raise ValueError("Asset names must contain only letters, digits, '.', '_' or '-'")
    return value


def finite(values, limit=10000):
    values = [float(value) for value in values]
    if any(not math.isfinite(value) or abs(value) > limit for value in values):
        raise ValueError("Expected finite, bounded scene values")
    return values


def runtime(vector):
    return [round(value, 9) for value in finite((vector.x, vector.z, -vector.y))]


def material_color(obj, index):
    if index >= len(obj.material_slots) or obj.material_slots[index].material is None:
        raise ValueError(f"Visual {obj.name} needs an opaque material viewport colour")
    color = finite(obj.material_slots[index].material.diffuse_color, limit=1)
    if min(color) < 0 or abs(color[3] - 1) > .000001:
        raise ValueError("Only opaque material viewport colours in [0, 1] are supported")
    return color[:3]


def evaluated_geometry(objects):
    """Return expanded triangle corners as (position, normal, linear colour)."""
    graph = bpy.context.evaluated_depsgraph_get()
    vertices = []
    for source in objects:
        obj = source.evaluated_get(graph)
        matrix = obj.matrix_world
        finite(value for row in matrix for value in row)
        determinant = matrix.to_3x3().determinant()
        if abs(determinant) < 1e-12:
            raise ValueError(f"Visual {obj.name} has a singular transform")
        normal_matrix = matrix.to_3x3().inverted().transposed()
        mesh = obj.to_mesh()
        try:
            mesh.calc_loop_triangles()
            for triangle in mesh.loop_triangles:
                color = material_color(obj, triangle.material_index)
                loops = list(triangle.loops)
                if determinant < 0:
                    loops[1], loops[2] = loops[2], loops[1]
                positions = [matrix @ mesh.vertices[mesh.loops[i].vertex_index].co for i in loops]
                if (positions[1] - positions[0]).cross(positions[2] - positions[0]).length < 1e-12:
                    raise ValueError(f"Visual {obj.name} contains a degenerate triangle")
                for loop, position in zip(loops, positions):
                    normal = normal_matrix @ mesh.corner_normals[loop].vector
                    if normal.length < 1e-12:
                        raise ValueError(f"Visual {obj.name} contains an invalid normal")
                    vertices.append((runtime(position), runtime(normal.normalized()), color))
        finally:
            obj.to_mesh_clear()
    if not vertices or len(vertices) > 65536:
        raise ValueError("A visual must have 1–65536 expanded triangle vertices")
    return vertices


def write_obj(path, vertices):
    lines = ["# Lauder 3D mesh; y-up metres; linear RGB material colours"]
    lines += ["v " + " ".join(f"{value:.9f}" for value in (*position, *color))
              for position, normal, color in vertices]
    lines += ["vn " + " ".join(f"{value:.9f}" for value in normal)
              for position, normal, color in vertices]
    for index in range(0, len(vertices), 3):
        lines.append("f " + " ".join(f"{i + 1}//{i + 1}" for i in range(index, index + 3)))
    Path(path).write_text("\n".join(lines) + "\n")


def actor_pose(root, frame):
    if root.parent is not None or root.constraints or root.animation_data is not None:
        raise ValueError("Actor roots are placement anchors; animate their child meshes, not the root")
    bpy.context.scene.frame_set(frame)
    root.location = (0, 0, 0)
    root.rotation_mode = "XYZ"
    root.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()


def export(output):
    scene = bpy.context.scene
    if int(scene.get("schema_version", 0)) != 1:
        raise ValueError("Expected a saved Lauder prototype scene, schema 1")
    if scene.camera is None or scene.camera.data.type != "ORTHO":
        raise ValueError("The saved source requires its orthographic camera")
    output.mkdir(parents=True, exist_ok=True)
    (output / "meshes").mkdir(exist_ok=True)
    scene.frame_set(1)
    pitch, yaw, vertical_size = finite((scene["camera_pitch"], scene["camera_yaw"], scene["camera_vertical_size"]))
    if not 0 < pitch < 90 or vertical_size <= 0:
        raise ValueError("Invalid orthographic camera settings")
    objects = sorted(bpy.data.collections["Room"].objects, key=lambda obj: obj.name)
    markers = {obj["marker"]: obj for obj in bpy.data.collections["Gameplay"].objects}
    package = {"version": 2, "generator": GENERATOR,
        "camera": {"pitch": pitch, "yaw": yaw, "vertical_size": vertical_size},
        "bounds": {"min": finite(scene["walk_min"]), "max": finite(scene["walk_max"])},
        "room_bounds": {"min": finite(scene["room_min"]), "max": finite(scene["room_max"])},
        "spawns": {name: runtime(markers[name + "_spawn"].matrix_world.translation)
                   for name in ("hero", "enemy")},
        "goal": {"position": runtime(markers["goal"].matrix_world.translation),
                 "radius": finite((markers["goal"]["radius"],))[0]},
        "exit": {"position": runtime(markers["exit"].matrix_world.translation),
                 "radius": finite((markers["exit"]["radius"],))[0]},
        "colliders": [], "visuals": [], "actors": {},
        "source": {"file": "blender/prototype/prototype.blend", "sha256": digest(bpy.data.filepath),
                   "exporter_sha256": digest(__file__), "blender": bpy.app.version_string,
                   "license": "MIT", "creator": "Lauder contributors",
                   "materials": "opaque linear RGB viewport colours; no shader graphs or baked lighting"}}
    for obj in objects:
        if obj.type != "MESH":
            continue
        name = safe_id(obj.name)
        vertices = evaluated_geometry([obj])
        mesh = "meshes/" + name + ".obj"
        write_obj(output / mesh, vertices)
        package["visuals"].append({"id": name, "mesh": mesh, "position": [0, 0, 0],
                                   "cutaway": bool(obj.get("cutaway", False))})
        if obj.get("collider", False):
            positions = [position for position, normal, color in vertices]
            package["colliders"].append({"id": name,
                "min": [min(v[i] for v in positions) for i in range(3)],
                "max": [max(v[i] for v in positions) for i in range(3)]})
    for name in ("hero", "enemy"):
        group = bpy.data.collections[name.title()]
        roots = [obj for obj in group.objects if obj.get("actor") == name]
        if len(roots) != 1:
            raise ValueError(f"Actor {name} requires exactly one placement root")
        parts = sorted((obj for obj in group.objects if obj.type == "MESH"), key=lambda obj: obj.name)
        frames = []
        actual = set()
        for spec in group["clips"]:
            clip, sample = safe_id(str(spec["clip"])), int(spec["sample"])
            key = (clip, sample)
            if clip not in CLIPS or not 0 <= sample < CLIPS[clip] or key in actual:
                raise ValueError(f"Invalid or duplicate actor pose: {key}")
            actual.add(key)
            actor_pose(roots[0], int(spec["frame"]))
            mesh = f"meshes/{name}-{clip}-{sample}.obj"
            write_obj(output / mesh, evaluated_geometry(parts))
            frames.append({"clip": clip, "sample": sample, "mesh": mesh})
        if actual != {(clip, sample) for clip, count in CLIPS.items() for sample in range(count)}:
            raise ValueError(f"Actor {name} is missing required poses")
        package["actors"][name] = {"frames": frames}
    package["files"] = {str(path.relative_to(output)): digest(path)
        for path in sorted(output.rglob("*")) if path.is_file() and path.name != "level.json"}
    (output / "level.json").write_text(json.dumps(package, indent=2) + "\n")
    print(f"Exported {len(package['visuals'])} 3D visuals and "
          f"{sum(len(a['frames']) for a in package['actors'].values())} actor poses; no sprite images")


def validate_output(output):
    if output.is_symlink():
        raise ValueError("Output must be a real generated directory, not a symlink")
    if not output.exists() or not any(output.iterdir()):
        return
    previous_manifest = output / "level.json"
    if not previous_manifest.is_file():
        raise ValueError("Output is not a generated Lauder package; use a fresh directory")
    previous = json.loads(previous_manifest.read_text())
    if (previous.get("source", {}).get("file") != "blender/prototype/prototype.blend"
            or previous.get("generator") not in ("lauder-blender-prototype-v1", GENERATOR)):
        raise ValueError("Refusing to replace an unrelated output directory")
    expected = set(previous.get("files", {})) | {"level.json"}
    actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
    if actual != expected:
        raise ValueError("Output contains untracked files; use a fresh directory")
    if any(path.is_symlink() for path in output.rglob("*")):
        raise ValueError("Output contains symlinks; use a fresh directory")
    expected_dirs = {"meshes"} | {
        str(Path(path).parent) for path in expected if Path(path).parent != Path(".")}
    if previous.get("generator") == "lauder-blender-prototype-v1":
        expected_dirs.add("textures")  # Old geometry-only controls created it empty.
    actual_dirs = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_dir()}
    if not actual_dirs <= expected_dirs:
        raise ValueError("Output contains unrelated directories; use a fresh directory")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=HERE / "prototype.blend")
    parser.add_argument("--output", type=Path, default=ROOT / "assets" / "prototype")
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = parser.parse_args(arguments)
    validate_output(args.output)
    output = args.output.resolve()
    bpy.ops.wm.open_mainfile(filepath=str(args.source.resolve()))
    output.parent.mkdir(parents=True, exist_ok=True)
    # Publish only a complete package. No source file is ever saved by export.
    with tempfile.TemporaryDirectory(prefix=".lauder-export-", dir=output.parent) as directory:
        staged = Path(directory) / "package"
        export(staged)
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
