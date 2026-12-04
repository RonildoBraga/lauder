"""Run once per Blender session to show the house-shell controls. Never saves or exports."""
import importlib.util
from pathlib import Path
import sys

import bpy

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
spec = importlib.util.spec_from_file_location("_lauder_house_shell", HERE / "shell.py")
shell = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = shell
spec.loader.exec_module(shell)


def editable(scene):
    return shell.control(scene, "partition-profile"), shell.control(scene, "opening.hall")


class LAUDER_HOUSE_OT_update_shell(bpy.types.Operator):
    bl_idname = "lauder_house.update_shell"
    bl_label = "Update house shell"
    bl_description = "Rebuild the generated structure and linked markers; no save, export or bake"
    bl_options = {"REGISTER", "UNDO"}

    @classmethod
    def poll(cls, context):
        if context.mode != "OBJECT":
            return False
        try:
            editable(context.scene)
            return True
        except ValueError:
            return False

    def execute(self, context):
        try:
            shell.update_shell(context.scene)
        except ValueError as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        self.report({"INFO"}, "House shell updated. Save and export deliberately; rebake changed appearance.")
        return {"FINISHED"}


class LAUDERHOUSE_PT_shell(bpy.types.Panel):
    bl_label = "House shell"
    bl_idname = "LAUDERHOUSE_PT_shell"
    bl_space_type, bl_region_type, bl_category = "VIEW_3D", "UI", "Lauder"

    def draw(self, context):
        layout = self.layout
        try:
            partition, hall = editable(context.scene)
        except ValueError:
            layout.label(text="Open the control-driven house source.")
            return
        layout.prop_search(context.window, "view_layer", context.scene, "view_layers", text="Floor")
        layout.prop(partition, '["wall_height"]', text="Internal partition height")
        layout.prop(hall, '["width"]', text="Hall opening width")
        layout.operator(LAUDER_HOUSE_OT_update_shell.bl_idname)
        if context.mode != "OBJECT":
            layout.label(text="Finish Edit Mode before updating.", icon="INFO")
        layout.label(text="Edit exterior orthogonal mesh; footprint/doors fixed.")
        layout.label(text="Windows derive from mesh; delivery cache is locked.")
        layout.label(text="Update, save, export, then refresh affected captures.")


def register():
    # Replace only this task's per-session UI; preserve the MCP and other extensions.
    classes = (LAUDER_HOUSE_OT_update_shell, LAUDERHOUSE_PT_shell)
    for cls in reversed(classes):
        base = bpy.types.Operator if issubclass(cls, bpy.types.Operator) else bpy.types.Panel
        previous = base.bl_rna_get_subclass_py(cls.__name__)
        if previous is not None:
            bpy.utils.unregister_class(previous)
    for cls in classes:
        bpy.utils.register_class(cls)


if __name__ == "__main__":
    register()
