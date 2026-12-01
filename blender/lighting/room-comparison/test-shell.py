"""Headless factory-scene authoring tests; never load or save an artist's source."""
import importlib.util
import itertools
import json
from pathlib import Path
import tempfile
import unittest

import bpy

spec = importlib.util.spec_from_file_location("room_shell", Path(__file__).with_name("shell.py"))
shell = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shell)


class ShellTests(unittest.TestCase):
    def setUp(self):
        if not bpy.app.background:
            raise RuntimeError("Run these tests headlessly, never in an artist's open scene")
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.scene = bpy.context.scene
        for name in ("Room plaster", "Room floor", "Room roof"):
            material = bpy.data.materials.new(name)
            material.use_nodes = True
        self.controls = shell.create_controls(self.scene)

    def snapshot(self):
        bpy.context.view_layer.update()
        return {obj["ld_id"]: (shell.bounds(obj), bool(obj["camera_hidden"]))
                for obj in self.scene.objects if obj.get("ld_room_generated")}

    def test_controls_and_explicit_rebuild_are_deterministic(self):
        self.assertEqual(shell.create_controls(self.scene), self.controls)
        self.assertEqual(len(self.scene.objects), 3)
        first = shell.update_shell(self.scene)
        before = self.snapshot()
        second = shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)
        self.assertEqual(len(first), len(second))
        self.assertTrue(all(obj.hide_select and not obj.hide_render for obj in second))
        self.assertTrue(all(tuple(obj.scale) == (1, 1, 1) for obj in second))
        self.assertTrue(all(len(obj.data.materials) == 1 for obj in second))
        surfaces = self.scene.collection.children["Room surfaces"]
        self.assertEqual(len(surfaces.objects), 0)
        self.assertEqual(len(surfaces.all_objects), len(second))
        self.assertEqual(len(surfaces.children), 1)
        self.assertTrue(surfaces.children[0].get("ld_room_generated_collection"))
        floor = before["room.shell.floor"][0]
        roof = before["room.shell.roof"][0]
        for actual, expected in zip(floor[0], (-3.24, -.18, -2.74)):
            self.assertAlmostEqual(actual, expected, places=5)
        self.assertAlmostEqual(floor[1][1], 0)
        self.assertAlmostEqual(roof[0][1], 3.2, places=5)
        self.assertAlmostEqual(roof[1][1], 3.4, places=5)

    def test_wall_samples_cover_once_except_actual_door_and_window(self):
        objects = shell.update_shell(self.scene)
        bpy.context.view_layer.update()
        walls = [(obj["ld_id"], *shell.bounds(obj), bool(obj["camera_hidden"]))
                 for obj in objects if obj["ld_role"] == "wall"]
        # Independent point oracle checks both openings and corner adjacency, away
        # from shared face boundaries. Hidden camera tops remain physical meshes.
        for x, y, z in itertools.product(
                (-3.12, -2.8, 0, .7, 1.4, 2.1, 2.8, 3.12),
                (.3, .8, 1.5, 2.3, 2.8, 3.1),
                (-2.62, -2.2, -1.8, -.8, .2, 2.2, 2.62)):
            in_outer = -3.24 < x < 3.24 and -2.74 < z < 2.74
            in_wall = in_outer and not (-3 < x < 3 and -2.5 < z < 2.5)
            door = .8 < x < 2 and z > 2.5 and y < 2.2
            window = x > 3 and -1.55 < z < -.05 and 1.2 < y < 2.4
            count = sum(all(a[i] < p < b[i] for i, p in enumerate((x, y, z)))
                        for _, a, b, _ in walls)
            self.assertEqual(count, int(in_wall and not door and not window), (x, y, z))
        for identity, low, high, hidden in walls:
            if ".front." in identity or ".right." in identity:
                self.assertEqual(hidden, low[1] >= .6 - shell.EPSILON)
                self.assertTrue(low[1] >= .6 - shell.EPSILON or high[1] <= .6 + shell.EPSILON)
            else:
                self.assertFalse(hidden)

    def test_authored_control_resize_drives_shell_without_scaling_generated_meshes(self):
        self.controls["footprint"].scale.x = 1.2
        self.controls["door"].scale.x = 1.25
        objects = shell.update_shell(self.scene)
        bpy.context.view_layer.update()
        floor = shell.bounds(next(o for o in objects if o["ld_role"] == "floor"))
        self.assertAlmostEqual(floor[0][0], -3.84, places=5)
        self.assertAlmostEqual(floor[1][0], 3.84, places=5)
        self.assertTrue(all(tuple(obj.scale) == (1, 1, 1) for obj in objects))
        front = [shell.bounds(o) for o in objects if ".wall.front." in o["ld_id"]]
        self.assertFalse(any(a[0] < .9 < b[0] and a[1] < 1 < b[1] for a, b in front))

    def test_invalid_control_preserves_previous_generated_result(self):
        shell.update_shell(self.scene)
        before = self.snapshot()
        self.controls["window"].rotation_euler.z = .2
        with self.assertRaisesRegex(ValueError, "axis-aligned box"):
            shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)
        self.controls["window"].rotation_euler.z = 0
        self.controls["door"].location.y -= 1
        with self.assertRaisesRegex(ValueError, "span its wall thickness"):
            shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)

    def test_generated_collection_refuses_unrelated_authored_objects(self):
        shell.update_shell(self.scene)
        before = self.snapshot()
        collection = self.scene.collection.children["Room surfaces"].children[0]
        authored = bpy.data.objects.new("Artist work", None)
        collection.objects.link(authored)
        with self.assertRaisesRegex(ValueError, "authored objects"):
            shell.update_shell(self.scene)
        self.assertEqual(self.snapshot(), before)
        self.assertIn(authored.name, self.scene.objects)

    def test_partial_controls_and_duplicate_identity_are_rejected(self):
        bpy.data.objects.remove(self.controls["door"], do_unlink=True)
        with self.assertRaisesRegex(ValueError, "partial controls"):
            shell.create_controls(self.scene)
        duplicate = self.controls["footprint"].copy()
        self.scene.collection.objects.link(duplicate)
        with self.assertRaisesRegex(ValueError, "duplicate source identity"):
            shell.create_controls(self.scene)

    def test_freshness_validation_is_read_only_and_accepts_uv_camera_setup(self):
        objects = shell.update_shell(self.scene)
        for obj in objects:
            obj.data.uv_layers.new(name="Lightmap")
            obj.visible_camera = not obj["camera_hidden"]
            obj.hide_select = False
        before, receipt = self.snapshot(), self.scene[shell.RECEIPT]
        self.assertEqual(shell.validate_current(self.scene)["producer"], shell.PRODUCER_HASH)
        self.assertEqual(self.snapshot(), before)
        self.assertEqual(self.scene[shell.RECEIPT], receipt)

    def test_stale_controls_and_manual_generated_changes_are_rejected_without_repair(self):
        objects = shell.update_shell(self.scene)
        matrix = self.controls["door"].matrix_world.copy()
        self.controls["door"].location.x += .1
        receipt = self.scene[shell.RECEIPT]
        with self.assertRaisesRegex(ValueError, "controls changed"):
            shell.validate_current(self.scene)
        self.assertEqual(self.scene[shell.RECEIPT], receipt)
        self.controls["door"].matrix_world = matrix
        shell.validate_current(self.scene)
        vertex = objects[0].data.vertices[0]
        original = vertex.co.copy()
        vertex.co.x += .1
        with self.assertRaisesRegex(ValueError, "generated shell changed"):
            shell.validate_current(self.scene)
        self.assertAlmostEqual(vertex.co.x, original.x + .1, places=5)
        self.assertEqual(self.scene[shell.RECEIPT], receipt)
        objects[0].data.vertices[0].co = original
        shell.validate_current(self.scene)
        objects[0]["camera_hidden"] = True
        with self.assertRaisesRegex(ValueError, "generated shell changed"):
            shell.validate_current(self.scene)

    def test_saved_receipt_survives_reload_and_rejects_a_different_helper(self):
        shell.update_shell(self.scene)
        with tempfile.TemporaryDirectory(prefix="room-shell-test-") as directory:
            path = str(Path(directory) / "factory-room.blend")
            bpy.ops.wm.save_as_mainfile(filepath=path, check_existing=False)
            bpy.ops.wm.open_mainfile(filepath=path, load_ui=False)
            receipt = shell.validate_current(bpy.context.scene)
            receipt["producer"] = "0" * 64
            bpy.context.scene[shell.RECEIPT] = json.dumps(receipt)
            with self.assertRaisesRegex(ValueError, "helper changed"):
                shell.validate_current(bpy.context.scene)


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(ShellTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    if not result.wasSuccessful():
        raise RuntimeError("Room shell authoring tests failed")
