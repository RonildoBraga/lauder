"""Cold session UI check: no test-harness imports prepare the house helper modules."""
import json
from pathlib import Path
import runpy
import sys

import bpy

HERE = Path(__file__).resolve().parent
source, baseline, output = (Path(value) for value in sys.argv[sys.argv.index("--") + 1:])
if not bpy.app.background:
    raise RuntimeError("Run this test through the headless scratch driver")
bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False)
if any(name in sys.modules for name in ("shell", "export", "level")):
    raise RuntimeError("House modules were already imported before the cold UI test")
runpy.run_path(str(HERE / "edit.py"), run_name="__main__")
runpy.run_path(str(HERE / "edit.py"), run_name="__main__")
control = next(obj for obj in bpy.context.scene.objects
               if obj.get("ld_id") == "house.control.partition-profile")
control["wall_height"] = 2.6
assert bpy.ops.lauder_house.update_shell() == {"FINISHED"}
from export import read_scene
from level import canonical
assert Path(sys.modules["export"].__file__).resolve() == HERE / "export.py"
ground = next(level for level in read_scene()["layout"]["levels"] if level["id"] == 0)
assert all(wall["height"] == 2.6 for wall in ground["walls"] if wall["role"] == "partition")
control["wall_height"] = 2.8
assert bpy.ops.lauder_house.update_shell() == {"FINISHED"}
assert canonical(read_scene()) == baseline.read_bytes()
(output / "ui-proof.json").write_text(json.dumps({
    "passed": True, "coldModuleLoad": True, "repeatedRegistration": True,
    "supportedEditAndRevert": True, "openArtistSceneTouched": False,
}, sort_keys=True, indent=2) + "\n")
