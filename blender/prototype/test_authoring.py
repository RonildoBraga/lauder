"""Real Blender controls for actor origins, editable poses and source privacy."""

from pathlib import Path
import runpy

import bpy


HERE = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(HERE / "prototype.blend"))
api = runpy.run_path(str(HERE / "export.py"))
root = bpy.data.objects["hero_root"]
parts = [obj for obj in bpy.data.collections["Hero"].objects if obj.type == "MESH"]

cases = 0
for frame in (1, 10, 14, 18, 22, 30, 35, 40, 50):
    for heading in range(8):
        api["actor_pose"](root, frame, heading)
        expected = [tuple(v) for tri in api["evaluated_triangles"](parts) for v in tri]
        root.location = (12, -3, 7)
        root.rotation_euler = (.4, -.5, .8)
        api["actor_pose"](root, frame, heading)
        actual = [tuple(v) for tri in api["evaluated_triangles"](parts) for v in tri]
        assert actual == expected, (frame, heading)
        cases += 1

api["actor_pose"](root, 35, 0)
blade = bpy.data.objects["hero_blade"]
old = [tuple(v) for tri in api["evaluated_triangles"]([blade]) for v in tri]
blade.location.z += .25
blade.keyframe_insert("location", frame=35)
api["actor_pose"](root, 35, 0)
new = [tuple(v) for tri in api["evaluated_triangles"]([blade]) for v in tri]
assert all(abs(b[2] - a[2] - .25) < .000001 for a, b in zip(old, new))

root.keyframe_insert("location", frame=35)
try:
    api["actor_pose"](root, 35, 0)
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
print(f"PASS {cases} actor-origin cases, edited pose, root-motion rejection and source paths")
