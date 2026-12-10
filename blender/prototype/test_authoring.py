"""Real Blender controls for geometry, local poses, material edits and privacy."""

import json
from pathlib import Path
import runpy
import tempfile

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(HERE / "prototype.blend"))
api = runpy.run_path(str(HERE / "export.py"))
root = bpy.data.objects["hero_root"]
parts = sorted((obj for obj in bpy.data.collections["Hero"].objects if obj.type == "MESH"), key=lambda obj: obj.name)

cases = 0
for frame in (1, 10, 14, 18, 22, 30, 35, 40, 50):
    api["actor_pose"](root, frame)
    expected = api["evaluated_geometry"](parts)
    root.location = (12, -3, 7)
    root.rotation_euler = (.4, -.5, .8)
    api["actor_pose"](root, frame)
    assert api["evaluated_geometry"](parts) == expected, frame
    cases += 1

api["actor_pose"](root, 35)
blade = bpy.data.objects["hero_blade"]
old = api["evaluated_geometry"]([blade])
blade.location.z += .25
blade.keyframe_insert("location", frame=35)
api["actor_pose"](root, 35)
new = api["evaluated_geometry"]([blade])
assert all(abs(b[0][1] - a[0][1] - .25) < .000001 for a, b in zip(old, new))

# Real complete exports retain their geometry when only the authoring camera
# changes. Camera-dependent capture meshes would fail this comparison.
with tempfile.TemporaryDirectory(prefix="lauder-camera-test-") as directory:
    first, second = Path(directory) / "first", Path(directory) / "second"
    api["export"](first)
    bpy.context.scene["camera_pitch"] = 51.0
    bpy.context.scene["camera_yaw"] = 19.0
    bpy.context.scene["camera_vertical_size"] = 19.0
    bpy.context.scene.camera.location += Vector((3, 8, 4))
    api["export"](second)
    a = json.loads((first / "level.json").read_text())
    b = json.loads((second / "level.json").read_text())
    assert a["camera"] != b["camera"]
    assert a["files"] == b["files"]

# Object-linked overrides must win over the mesh's shared material slots.
crate = bpy.data.objects["crate"]
before = api["evaluated_geometry"]([crate])
override = crate.material_slots[0].material.copy()
override.diffuse_color = (.2, .7, .15, 1)
crate.material_slots[0].link = "OBJECT"
crate.material_slots[0].material = override
bpy.context.view_layer.update()
after = api["evaluated_geometry"]([crate])
assert [v[:2] for v in before] == [v[:2] for v in after]
assert all(max(abs(value - expected) for value, expected in zip(v[2], (.2, .7, .15))) < 1e-6 for v in after)
assert before != after
override.diffuse_color = (.2, .7, .15, .5)
try:
    api["evaluated_geometry"]([crate])
except ValueError:
    pass
else:
    raise AssertionError("Unsupported transparent material was silently made opaque")
override.diffuse_color = (.2, .7, .15, 1)

# Evaluated smooth normals survive rotation, nonuniform scale and reflection;
# mirrored transforms must reverse triangle winding without flipping shading.
bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8)
sphere = bpy.context.object
sphere.data.materials.append(override)
sphere.scale = (-2, 1.5, .7)
sphere.rotation_euler = (.21, -.37, .52)
for polygon in sphere.data.polygons:
    polygon.use_smooth = True
bpy.context.view_layer.update()
vertices = api["evaluated_geometry"]([sphere])
varying = False
for index in range(0, len(vertices), 3):
    triangle = vertices[index:index + 3]
    positions = [Vector(v[0]) for v in triangle]
    face_normal = (positions[1] - positions[0]).cross(positions[2] - positions[0]).normalized()
    normals = [Vector(v[1]) for v in triangle]
    assert all(abs(n.length - 1) < 1e-6 and n.dot(face_normal) > .5 for n in normals)
    varying |= (normals[0] - normals[1]).length > .01
assert varying, "Smooth corner normals were replaced with flat face normals"

root.keyframe_insert("location", frame=35)
try:
    api["actor_pose"](root, 35)
except ValueError:
    pass
else:
    raise AssertionError("Animated root silently changed placement")

for screen in bpy.data.screens:
    for area in screen.areas:
        for space in area.spaces:
            params = getattr(space, "params", None)
            if params is not None and hasattr(params, "directory"):
                assert params.directory in ("//", b"//")
                assert params.filename in ("", b"")
assert len(bpy.data.libraries) == 0
assert all(not image.filepath for image in bpy.data.images if image.type != "RENDER_RESULT")
print(f"PASS {cases} actor-origin cases, edited pose, camera independence, material overrides, "
      "smooth/mirrored normals, root-motion rejection and source paths")
