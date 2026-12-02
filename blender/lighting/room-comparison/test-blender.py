"""Headless geometry regressions on disposable meshes; never open/save artist sources."""
from pathlib import Path
import sys
import unittest

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bake

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


class GeometryTests(unittest.TestCase):
    def setUp(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.mesh.primitive_cube_add(size=1)
        self.obj = bpy.context.object
        self.obj["ld_id"] = "test.cube"
        self.obj.data.uv_layers.active.name = "Lightmap"
        material = bpy.data.materials.new("Test PBR")
        material.use_nodes = True
        self.obj.data.materials.append(material)

    def export(self):
        bpy.context.view_layer.update()
        return bake.geometry([self.obj], C, bpy.context.evaluated_depsgraph_get())[0]

    def assert_winding_matches_normals(self, mesh):
        self.assertEqual(len(mesh["indices"]), 36)
        for start in range(0, len(mesh["indices"]), 3):
            indices = mesh["indices"][start:start + 3]
            a, b, c = (Vector(mesh["positions"][i]) for i in indices)
            normal = (b - a).cross(c - a)
            for index in indices:
                self.assertGreater(normal.dot(Vector(mesh["normals"][index])), 0)

    def test_positive_world_transform_keeps_triangle_winding_and_normal_consistent(self):
        self.obj.location = (1, 2, 3)
        self.obj.rotation_euler = (.1, .2, .3)
        self.obj.scale = (1.2, .8, 2)
        self.assert_winding_matches_normals(self.export())

    def test_unapplied_reflection_is_rejected(self):
        self.obj.scale.x = -1
        with self.assertRaisesRegex(ValueError, "apply mirror/negative scale before bake"):
            self.export()

    def test_inherited_reflection_is_also_rejected(self):
        parent = bpy.data.objects.new("Mirrored parent", None)
        bpy.context.scene.collection.objects.link(parent)
        parent.scale.x = -1
        self.obj.parent = parent
        with self.assertRaisesRegex(ValueError, "apply mirror/negative scale before bake"):
            self.export()

    def test_zero_scale_has_an_explicit_authoring_error(self):
        self.obj.scale.y = 0
        with self.assertRaisesRegex(ValueError, "apply mirror/negative scale before bake"):
            self.export()

    def test_applied_mirror_exports_consistent_geometry(self):
        self.obj.scale.x = -1
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        self.assert_winding_matches_normals(self.export())


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("Run only in a new background Blender process with --factory-startup")
    result = unittest.TextTestRunner().run(unittest.defaultTestLoader.loadTestsFromTestCase(GeometryTests))
    if not result.wasSuccessful():
        raise SystemExit(1)
