"""Run once in Blender's Text Editor to register this session's house lighting panel.

No installation, file save, export, capture or game launch occurs. The saved scene
owns the lights; this script only supplies a checked viewport preview and controls.
"""
from pathlib import Path
import sys

import bpy

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "blender"))
from lighting.profile import read_blender


class LAUDER_OT_sunset_preview(bpy.types.Operator):
    bl_idname = "lauder.sunset_preview"
    bl_label = "Exterior light control"
    bl_description = "Inspect source lights globally; the separate candle fixture tests room filtering"

    @classmethod
    def poll(cls, context):
        return context.area is not None and context.area.type == 'VIEW_3D'

    def execute(self, context):
        try:
            read_blender(context.scene)
        except (KeyError, TypeError, ValueError) as error:
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        shading = context.space_data.shading
        shading.type = 'MATERIAL'
        shading.use_scene_lights = True
        shading.use_scene_world = False
        shading.studiolight_intensity = 0
        self.report({'INFO'}, "Global source-light control; room filtering is tested in the candle pilot")
        return {'FINISHED'}


class LAUDER_OT_solid_editing(bpy.types.Operator):
    bl_idname = "lauder.solid_editing"
    bl_label = "Solid editing"
    bl_description = "Return to neutral workbench shading; scene lights remain unchanged"

    @classmethod
    def poll(cls, context):
        return context.area is not None and context.area.type == 'VIEW_3D'

    def execute(self, context):
        context.space_data.shading.type = 'SOLID'
        return {'FINISHED'}


class LAUDER_PT_lighting(bpy.types.Panel):
    bl_label = "Lauder lighting"
    bl_idname = "LAUDER_PT_lighting"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_category = "Lauder"

    def draw(self, context):
        layout = self.layout
        layout.label(text="House · source-light control")
        layout.prop_search(context.window, "view_layer", context.scene, "view_layers", text="Floor")
        layout.operator("lauder.sunset_preview", icon='LIGHT_SUN')
        layout.operator("lauder.solid_editing", icon='SHADING_SOLID')
        try:
            read_blender(context.scene)
        except (KeyError, TypeError, ValueError) as error:
            layout.label(text=str(error), icon='ERROR')
            return
        lights = {obj.get("ld_id"): obj for obj in context.scene.objects if obj.type == 'LIGHT'}
        for role in ("key", "fill"):
            lamp = lights["lighting." + role].data
            box = layout.box()
            box.label(text="Warm sun" if role == "key" else "Cool fill")
            box.prop(lamp, "color", text="Colour")
            box.prop(lamp, "energy", text="Energy")
        layout.prop(context.scene.view_settings, "exposure")
        layout.label(text="Save, export and rebake light edits.")
        layout.label(text="Native lighting is an approximation.")
        layout.label(text="Room filtering: separate candle pilot.")


CLASSES = (LAUDER_OT_sunset_preview, LAUDER_OT_solid_editing, LAUDER_PT_lighting)


def register():
    # The retired bridge extension can remain registered in a long-lived Blender
    # session even after its source is removed. Replace only its obsolete panel;
    # preserve other extensions, especially the active Blender MCP connection.
    previous = getattr(bpy.types, "LAUDER_PT_levels", None)
    if previous is not None and previous.__module__.startswith("bl_ext.lauder.lauder_levels"):
        bpy.utils.unregister_class(previous)
    for cls in reversed(CLASSES):
        previous = getattr(bpy.types, cls.__name__, None)
        if previous is not None:
            bpy.utils.unregister_class(previous)
    for cls in CLASSES:
        bpy.utils.register_class(cls)


if __name__ == "__main__":
    register()
