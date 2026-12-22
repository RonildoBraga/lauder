"""Editable Buried Gate poses and the bounded, actor-local OBJ export."""

from math import isfinite
from pathlib import Path

import bpy
from mathutils import Matrix

GROUPS = {"hero": "BG_Traveller", "enemy": "BG_Sentry"}
POSES = [(clip, sample) for clip, count in (("idle", 1), ("walk", 4), ("attack", 3), ("guard", 1))
         for sample in range(count)]


def _runtime_part(source):
    """Simplify cloth before solidifying it. Never edit the detailed source."""
    obj = source.copy()
    bpy.context.scene.collection.objects.link(obj)
    obj.hide_viewport = False
    obj.hide_set(False)
    part = source.name.removeprefix(source.parent.name.removesuffix("Root")).split(".")[0]
    budgets = {"Mantle": 310, "Wind_ribbon": 85, "Hood": 125, "Surcoat": 144, "Hem": 65,
               "Scarf_wrap": 72, "Buckler": 64, "Helm": 60}
    budget = budgets.get(part, 44)
    if len(obj.data.vertices) > budget:
        simplify = obj.modifiers.new("Runtime detail", "DECIMATE")
        simplify.ratio = budget / len(obj.data.vertices)
        obj.modifiers.move(len(obj.modifiers) - 1, 0)
    return obj


def _runtime(vector):
    # Both actors look along their own +Y in the file. Runtime forward is +Z.
    return -vector.x, vector.z, vector.y


def _write_pose(path, objects):
    graph = bpy.context.evaluated_depsgraph_get()
    positions, normals, faces = {}, {}, []
    for source in objects:
        obj = source.evaluated_get(graph)
        # Ignore only the marker's location and facing. The game supplies both.
        scale = Matrix.Diagonal((*obj.parent.scale, 1))
        matrix = scale @ obj.matrix_parent_inverse @ obj.matrix_basis
        normal_matrix = matrix.to_3x3().inverted().transposed()
        flip = matrix.determinant() < 0
        mesh = obj.data
        mesh.calc_loop_triangles()
        for triangle in mesh.loop_triangles:
            color = obj.material_slots[triangle.material_index].material.diffuse_color
            if color[3] != 1 or not all(0 <= c <= 1 for c in color):
                raise ValueError(f"Expected opaque linear RGB on {obj.name}")
            outward = (normal_matrix @ triangle.normal).normalized()
            if not outward.length > 0:
                raise ValueError(f"Degenerate actor triangle on {obj.name}")
            face = []
            for loop in triangle.loops:
                position = matrix @ mesh.vertices[mesh.loops[loop].vertex_index].co
                normal = (normal_matrix @ mesh.corner_normals[loop].vector).normalized()
                # Tight folds can double back on themselves after simplification.
                if normal.dot(outward) < .01:
                    normal = outward
                vi = positions.setdefault((*_runtime(position), *color[:3]), len(positions) + 1)
                ni = normals.setdefault(_runtime(normal), len(normals) + 1)
                face.append(f"{vi}//{ni}")
            faces.append("f " + " ".join(reversed(face) if flip else face))
    if not faces or max(len(positions), len(normals), len(faces)) > 65536:
        raise ValueError(f"Actor mesh exceeds record bounds or is empty: {path.name}")

    def line(kind, *values):
        if not all(isfinite(v) and abs(v) <= 10000 for v in values):
            raise ValueError(f"Invalid actor mesh values: {path.name}")
        return kind + " " + " ".join(f"{v:.7g}" for v in values)

    floor = min(p[1] for p in positions)
    lines = [line("v", x, y-floor, z, r, g, b) for x, y, z, r, g, b in positions]
    lines.extend(line("vn", *n) for n in normals)
    lines.extend(faces)
    path.write_text("\n".join(lines) + "\n", encoding="ascii")
    if path.stat().st_size > 8 * 1024 * 1024:
        raise ValueError(f"Actor mesh exceeds 8 MiB: {path.name}")


def export(output):
    """Bake the nine saved poses per actor into indexed, actor-local meshes."""
    output = Path(output)
    (output / "actors").mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    original_frame = scene.frame_current
    actors, parts = {}, {}
    try:
        for name, group in GROUPS.items():
            objects = bpy.data.collections[group].objects
            root = objects[group + "_Root"]
            if (root.get("actor") != name or root.parent or root.constraints or root.animation_data
                    or min(root.scale) <= 0):
                raise ValueError(f"{root.name} must remain a static placement marker")
            actors[name] = {"frames": []}
            parts[name] = []
            for obj in sorted(objects, key=lambda obj: obj.name):
                if obj == root:
                    continue
                if obj.type != "MESH" or obj.parent != root or obj.constraints:
                    raise ValueError(f"Expected an unconstrained mesh parented to {root.name}: {obj.name}")
                parts[name].append(_runtime_part(obj))
        for frame, (clip, sample) in enumerate(POSES, 1):
            scene.frame_set(frame)
            for name, objects in parts.items():
                mesh = f"actors/{name}-{clip}-{sample}.obj"
                _write_pose(output / mesh, objects)
                actors[name]["frames"].append({"clip": clip, "sample": sample, "mesh": mesh})
    finally:
        bpy.data.batch_remove(ids=[obj for objects in parts.values() for obj in objects])
        scene.frame_set(original_frame)
    return actors
