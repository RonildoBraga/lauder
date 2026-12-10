"""Portable full-3D asset checks, plus opt-in saved-Blender authoring controls.

python3 tests/test_export.py
python3 tests/test_export.py --blender
"""

import hashlib
import json
import math
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets" / "prototype"
SOURCE = ROOT / "blender" / "prototype" / "prototype.blend"
EXPORTER = ROOT / "blender" / "prototype" / "export.py"
RUN_BLENDER = "--blender" in sys.argv
if RUN_BLENDER:
    sys.argv.remove("--blender")


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def obj_read(path):
    positions, colors, normals, triangles = [], [], [], []
    for line in Path(path).read_text().splitlines():
        words = line.split()
        if not words or words[0].startswith("#"):
            continue
        if words[0] == "v":
            if len(words) != 7:
                raise AssertionError("Vertices require position and linear RGB colour")
            positions.append(list(map(float, words[1:4])))
            colors.append(list(map(float, words[4:7])))
        elif words[0] == "vn":
            if len(words) != 4:
                raise AssertionError("Normals require three components")
            normals.append(list(map(float, words[1:])))
        elif words[0] == "f":
            triangles.append(words[1:])
        else:
            raise AssertionError(f"Unexpected OBJ directive {words[0]}")
    return positions, colors, normals, triangles


def blender_command(script):
    return ["blender", "--background", "--factory-startup", "--python-exit-code", "1", "--python", str(script)]


class ExportContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.package = json.loads((ASSETS / "level.json").read_text())

    def test_source_and_payload_receipts(self):
        self.assertEqual(self.package["version"], 2)
        self.assertEqual(self.package["generator"], "lauder-blender-prototype-v2")
        self.assertEqual(self.package["source"]["sha256"], sha(SOURCE))
        self.assertEqual(self.package["source"]["exporter_sha256"], sha(EXPORTER))
        for name, expected in self.package["files"].items():
            path = (ASSETS / name).resolve()
            self.assertTrue(path.is_relative_to(ASSETS.resolve()))
            self.assertEqual(expected, sha(path), name)
        actual = {str(p.relative_to(ASSETS)) for p in ASSETS.rglob("*")
                  if p.is_file() and p.name != "level.json"}
        self.assertEqual(set(self.package["files"]), actual)

    def test_required_local_pose_coverage(self):
        for name in ("hero", "enemy"):
            frames = self.package["actors"][name]["frames"]
            actual = {(frame["clip"], frame["sample"]) for frame in frames}
            expected = {(clip, sample)
                        for clip, count in (("idle", 1), ("walk", 4), ("attack", 3), ("guard", 1))
                        for sample in range(count)}
            self.assertEqual(actual, expected)
            self.assertEqual(len(frames), len(expected))
            for frame in frames:
                self.assertEqual(set(frame), {"clip", "sample", "mesh"})
                positions, colors, _, _ = obj_read(ASSETS / frame["mesh"])
                self.assertGreater(len(set(tuple(c) for c in colors)), 3)
                self.assertAlmostEqual(min(p[1] for p in positions), 0, places=6)
                self.assertLess(max(abs(p[0]) for p in positions), 1)
                self.assertLess(max(abs(p[2]) for p in positions), 1.5)

    def test_mesh_normals_colours_and_winding(self):
        for path in (ASSETS / "meshes").glob("*.obj"):
            positions, colors, normals, faces = obj_read(path)
            self.assertTrue(faces)
            self.assertEqual(len(positions), len(faces) * 3)
            self.assertEqual(len(positions), len(normals))
            self.assertLessEqual(len(positions), 65536)
            self.assertLessEqual(path.stat().st_size, 8 * 1024 * 1024)
            for position in positions:
                self.assertTrue(all(math.isfinite(v) and abs(v) <= 10000 for v in position))
            for color in colors:
                self.assertTrue(all(math.isfinite(v) and 0 <= v <= 1 for v in color))
            for normal in normals:
                # Blender evaluates normals in float32; preserve the authored
                # smooth normal rather than requiring double-precision output.
                self.assertAlmostEqual(sum(v * v for v in normal), 1, delta=1e-6)
            for face in faces:
                self.assertEqual(len(face), 3)
                corners = []
                face_normals = []
                for reference in face:
                    v, normal = map(int, reference.split("//"))
                    self.assertTrue(1 <= v <= len(positions))
                    self.assertTrue(1 <= normal <= len(normals))
                    corners.append(positions[v - 1])
                    face_normals.append(normals[normal - 1])
                ab = [b - a for a, b in zip(corners[0], corners[1])]
                ac = [c - a for a, c in zip(corners[0], corners[2])]
                cross = (ab[1] * ac[2] - ab[2] * ac[1], ab[2] * ac[0] - ab[0] * ac[2],
                         ab[0] * ac[1] - ab[1] * ac[0])
                self.assertGreater(sum(v * v for v in cross), 1e-12)
                self.assertTrue(all(sum(a * b for a, b in zip(cross, n)) > 0 for n in face_normals))

    def test_doorway_is_open_at_body_height(self):
        colliders = self.package["colliders"]
        for z in (3.25, 3.5, 3.75):
            blocking = [c["id"] for c in colliders
                        if c["min"][0] < .28 and c["max"][0] > -.28
                        and c["min"][2] < z + .28 and c["max"][2] > z - .28
                        and c["min"][1] < 1.65 and c["max"][1] > .01]
            self.assertEqual(blocking, [])
        self.assertTrue(any(c["id"] == "door_lintel" and c["min"][1] > 1.65 for c in colliders))

    def test_mesh_only_package_and_portable_metadata(self):
        self.assertFalse((ASSETS / "textures").exists())
        self.assertTrue(all(Path(path).suffix == ".obj" for path in self.package["files"]))
        entries = list(self.package["visuals"])
        for actor in self.package["actors"].values():
            entries.extend(actor["frames"])
            self.assertEqual(set(actor), {"frames"})
        for entry in entries:
            self.assertNotIn("capture", entry)
            self.assertNotIn("texture", entry)
            self.assertNotIn("heading", entry)
            self.assertIn(entry["mesh"], self.package["files"])
        text = (ASSETS / "level.json").read_text()
        self.assertNotIn(str(ROOT), text)
        self.assertNotIn("geometry_only", self.package)

    @unittest.skipUnless(RUN_BLENDER, "use --blender for saved-source mutation controls")
    def test_saved_edit_changes_mesh_colour_and_collision_without_runtime(self):
        self.assertIsNotNone(shutil.which("blender"))
        before_source = sha(SOURCE)
        with tempfile.TemporaryDirectory(prefix="lauder-export-test-") as directory:
            temp = Path(directory)
            edited = temp / "edited.blend"
            mutation = temp / "edit.py"
            mutation.write_text("import bpy\n"
                f"bpy.ops.wm.open_mainfile(filepath={str(SOURCE)!r})\n"
                "crate=bpy.data.objects['crate']\n"
                "crate.location.x += 0.3\n"
                "material=crate.material_slots[0].material.copy()\n"
                "material.diffuse_color=(.2,.7,.15,1)\n"
                "crate.material_slots[0].link='OBJECT'\n"
                "crate.material_slots[0].material=material\n"
                f"bpy.ops.wm.save_as_mainfile(filepath={str(edited)!r}, compress=True)\n")
            subprocess.run(blender_command(mutation), check=True, capture_output=True, text=True)
            subprocess.run(blender_command(EXPORTER) + ["--", "--source", str(edited),
                            "--output", str(temp / "export")], check=True, capture_output=True, text=True)
            changed = json.loads((temp / "export" / "level.json").read_text())
            old = next(c for c in self.package["colliders"] if c["id"] == "crate")
            new = next(c for c in changed["colliders"] if c["id"] == "crate")
            self.assertAlmostEqual(new["min"][0] - old["min"][0], .3, places=5)
            old_vertices, old_colors, _, _ = obj_read(ASSETS / "meshes" / "crate.obj")
            new_vertices, new_colors, _, _ = obj_read(temp / "export" / "meshes" / "crate.obj")
            self.assertEqual(len(old_vertices), len(new_vertices))
            for a, b in zip(old_vertices, new_vertices):
                self.assertAlmostEqual(b[0] - a[0], .3, places=5)
                self.assertAlmostEqual(b[1], a[1], places=6)
                self.assertAlmostEqual(b[2], a[2], places=6)
            self.assertNotEqual(old_colors, new_colors)
            for color in new_colors:
                for value, expected in zip(color, (.2, .7, .15)):
                    self.assertAlmostEqual(value, expected, places=6)
            self.assertNotEqual(changed["source"]["sha256"], self.package["source"]["sha256"])
        self.assertEqual(before_source, sha(SOURCE))

    @unittest.skipUnless(RUN_BLENDER, "use --blender for source authoring controls")
    def test_actor_origin_pose_material_normals_camera_and_source_paths(self):
        before_source = sha(SOURCE)
        result = subprocess.run(blender_command(ROOT / "blender" / "prototype" / "test_authoring.py"),
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS 9 actor-origin cases", result.stdout)
        self.assertEqual(sha(SOURCE), before_source)

    @unittest.skipUnless(RUN_BLENDER, "use --blender for output publication controls")
    def test_publication_preserves_unrelated_files_and_previous_package(self):
        command = blender_command(EXPORTER) + ["--"]
        with tempfile.TemporaryDirectory(prefix="lauder-publication-test-") as directory:
            temp = Path(directory)
            unrelated = temp / "unrelated"
            unrelated.mkdir()
            sentinel = unrelated / "authored.txt"
            sentinel.write_text("keep me")
            for destination in (unrelated, temp / "symlink"):
                if destination.name == "symlink":
                    destination.symlink_to(unrelated, target_is_directory=True)
                result = subprocess.run(command + ["--output", str(destination)], capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(sentinel.read_text(), "keep me")
            generated = temp / "generated"
            for _ in range(2):
                result = subprocess.run(command + ["--output", str(generated)], capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            before = {str(p.relative_to(generated)): sha(p) for p in generated.rglob("*") if p.is_file()}
            extra = generated / "personal"
            extra.mkdir()
            result = subprocess.run(command + ["--output", str(generated)], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertTrue(extra.is_dir())
            extra.rmdir()
            obsolete_name = generated / "textures"
            obsolete_name.mkdir()
            result = subprocess.run(command + ["--output", str(generated)], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertTrue(obsolete_name.is_dir())
            obsolete_name.rmdir()
            link = generated / "meshes" / "private.obj"
            link.symlink_to(sentinel)
            result = subprocess.run(command + ["--output", str(generated)], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(sentinel.read_text(), "keep me")
            link.unlink()
            broken = temp / "broken.blend"
            mutation = temp / "break.py"
            mutation.write_text("import bpy\n"
                f"bpy.ops.wm.open_mainfile(filepath={str(SOURCE)!r})\n"
                "bpy.data.objects['crate'].material_slots[0].material.diffuse_color=(.2,.7,.15,.5)\n"
                f"bpy.ops.wm.save_as_mainfile(filepath={str(broken)!r})\n")
            subprocess.run(blender_command(mutation), check=True, capture_output=True, text=True)
            result = subprocess.run(command + ["--source", str(broken), "--output", str(generated)],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            after = {str(p.relative_to(generated)): sha(p) for p in generated.rglob("*") if p.is_file()}
            self.assertEqual(after, before)


if __name__ == "__main__":
    unittest.main()
