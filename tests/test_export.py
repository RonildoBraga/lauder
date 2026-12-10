"""Portable asset checks, plus an opt-in real saved-Blender-edit regression.

python3 tests/test_export.py
python3 tests/test_export.py --blender
"""

import hashlib
import json
import math
from pathlib import Path
import shutil
import struct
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
    vertices, uvs, triangles = [], [], []
    for line in Path(path).read_text().splitlines():
        words = line.split()
        if not words:
            continue
        if words[0] == "v":
            vertices.append(list(map(float, words[1:])))
        elif words[0] == "vt":
            uvs.append(list(map(float, words[1:])))
        elif words[0] == "f":
            triangles.append(words[1:])
    return vertices, uvs, triangles


class ExportContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.package = json.loads((ASSETS / "level.json").read_text())

    def test_source_and_payload_receipts(self):
        self.assertEqual(self.package["source"]["sha256"], sha(SOURCE))
        self.assertEqual(self.package["source"]["exporter_sha256"], sha(EXPORTER))
        for name, expected in self.package["files"].items():
            path = (ASSETS / name).resolve()
            self.assertTrue(path.is_relative_to(ASSETS.resolve()))
            self.assertEqual(expected, sha(path), name)
        actual = {str(p.relative_to(ASSETS)) for p in ASSETS.rglob("*")
                  if p.is_file() and p.name != "level.json"}
        self.assertEqual(set(self.package["files"]), actual)

    def test_required_animation_coverage(self):
        for name in ("hero", "enemy"):
            frames = self.package["actors"][name]["frames"]
            actual = {(f["clip"], f["heading"], f["sample"]) for f in frames}
            expected = {(clip, heading, sample)
                        for clip, count in (("idle", 1), ("walk", 4), ("attack", 3), ("guard", 1))
                        for heading in range(8) for sample in range(count)}
            self.assertEqual(actual, expected)
            self.assertEqual(len(frames), len(expected))

    def test_camera_projection_matches_every_exported_uv(self):
        pitch = math.radians(self.package["camera"]["pitch"])
        yaw = math.radians(self.package["camera"]["yaw"])
        right = (math.cos(yaw), 0, -math.sin(yaw))
        up = (-math.sin(pitch) * math.sin(yaw), math.cos(pitch), -math.sin(pitch) * math.cos(yaw))
        entries = [(entry, None) for entry in self.package["visuals"]]
        for actor in self.package["actors"].values():
            entries += [(entry, actor["atlas_size"]) for entry in actor["frames"]]
        for entry, atlas in entries:
            vertices, uvs, triangles = obj_read(ASSETS / entry["mesh"])
            self.assertEqual(len(vertices), len(uvs), entry["mesh"])
            self.assertEqual(len(vertices), len(triangles) * 3)
            origin, span = entry["capture"]["position"], entry["capture"]["span"]
            for vertex, uv in zip(vertices, uvs):
                delta = [v - p for v, p in zip(vertex, origin)]
                u = .5 + sum(a * b for a, b in zip(delta, right)) / span
                v = .5 + sum(a * b for a, b in zip(delta, up)) / span
                if atlas:
                    x, y, w, h = entry["atlas_rect"]
                    u, v = (x + u * w) / atlas[0], 1 - (y + (1 - v) * h) / atlas[1]
                # Blender uses float32 matrices. This is below 0.02 texels even
                # on our largest image, independently of the exporter's math.
                self.assertAlmostEqual(uv[0], u, delta=0.00001, msg=entry["mesh"])
                self.assertAlmostEqual(uv[1], v, delta=0.00001, msg=entry["mesh"])

    def test_obj_has_complete_unit_normals(self):
        for path in (ASSETS / "meshes").glob("*.obj"):
            normals, faces = [], []
            vertices, uvs, _ = obj_read(path)
            for line in path.read_text().splitlines():
                words = line.split()
                if words and words[0] == "vn":
                    normals.append(list(map(float, words[1:])))
                elif words and words[0] == "f":
                    faces.append(words[1:])
            self.assertEqual(len(normals), len(faces), path.name)
            for normal in normals:
                self.assertAlmostEqual(sum(v * v for v in normal), 1, places=7)
            for face in faces:
                self.assertEqual(len(face), 3)
                for reference in face:
                    v, uv, normal = map(int, reference.split("/"))
                    self.assertTrue(1 <= v <= len(vertices))
                    self.assertTrue(1 <= uv <= len(uvs))
                    self.assertTrue(1 <= normal <= len(normals))

    def test_doorway_is_open_at_body_height(self):
        colliders = self.package["colliders"]
        for z in (3.25, 3.5, 3.75):
            blocking = [c["id"] for c in colliders
                        if c["min"][0] < .28 and c["max"][0] > -.28
                        and c["min"][2] < z + .28 and c["max"][2] > z - .28
                        and c["min"][1] < 1.65 and c["max"][1] > .01]
            self.assertEqual(blocking, [])
        self.assertTrue(any(c["id"] == "door_lintel" and c["min"][1] > 1.65 for c in colliders))

    def test_texture_size_and_portable_metadata(self):
        allocation = 0
        for path in (ASSETS / "textures").glob("*.png"):
            data = path.read_bytes()
            self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
            width, height, bits, mode = struct.unpack(">IIBB", data[16:26])
            self.assertEqual((bits, mode), (8, 6))
            self.assertLessEqual(max(width, height), 2048)
            self.assertLessEqual(len(data), 1048576, path.name)
            allocation += width * height * 4
        self.assertLessEqual(allocation, 32 * 1024 * 1024)
        self.assertNotIn(str(ROOT), (ASSETS / "level.json").read_text())

    @unittest.skipUnless(RUN_BLENDER, "use --blender for the saved-source mutation regression")
    def test_saved_edit_changes_mesh_and_collision_without_runtime(self):
        blender = shutil.which("blender")
        self.assertIsNotNone(blender)
        before_source = sha(SOURCE)
        with tempfile.TemporaryDirectory(prefix="lauder-export-test-") as directory:
            temp = Path(directory)
            edited = temp / "edited.blend"
            mutation = temp / "edit.py"
            mutation.write_text("import bpy\n"
                f"bpy.ops.wm.open_mainfile(filepath={str(SOURCE)!r})\n"
                "bpy.data.objects['crate'].location.x += 0.3\n"
                f"bpy.ops.wm.save_as_mainfile(filepath={str(edited)!r}, compress=True)\n")
            subprocess.run([blender, "--background", "--factory-startup", "--python-exit-code", "1",
                            "--python", str(mutation)], check=True, capture_output=True, text=True)
            subprocess.run([blender, "--background", "--factory-startup", "--python-exit-code", "1",
                            "--python", str(EXPORTER), "--", "--source", str(edited),
                            "--output", str(temp / "export"), "--geometry-only"],
                           check=True, capture_output=True, text=True)
            changed = json.loads((temp / "export" / "level.json").read_text())
            old = next(c for c in self.package["colliders"] if c["id"] == "crate")
            new = next(c for c in changed["colliders"] if c["id"] == "crate")
            self.assertAlmostEqual(new["min"][0] - old["min"][0], .3, places=5)
            old_vertices = obj_read(ASSETS / "meshes" / "crate.obj")[0]
            new_vertices = obj_read(temp / "export" / "meshes" / "crate.obj")[0]
            self.assertEqual(len(old_vertices), len(new_vertices))
            for a, b in zip(old_vertices, new_vertices):
                self.assertAlmostEqual(b[0] - a[0], .3, places=5)
                self.assertAlmostEqual(b[1], a[1], places=6)
                self.assertAlmostEqual(b[2], a[2], places=6)
            self.assertNotEqual(changed["source"]["sha256"], self.package["source"]["sha256"])
        self.assertEqual(before_source, sha(SOURCE))

    @unittest.skipUnless(RUN_BLENDER, "use --blender for source authoring controls")
    def test_actor_origin_pose_edits_and_source_paths(self):
        before_source = sha(SOURCE)
        result = subprocess.run(["blender", "--background", "--factory-startup", "--python-exit-code", "1",
            "--python", str(ROOT / "blender" / "prototype" / "test_authoring.py")],
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS 72 actor-origin cases", result.stdout)
        self.assertEqual(sha(SOURCE), before_source)

    @unittest.skipUnless(RUN_BLENDER, "use --blender for output publication controls")
    def test_publication_preserves_unrelated_files(self):
        command = ["blender", "--background", "--factory-startup", "--python-exit-code", "1",
                   "--python", str(EXPORTER), "--", "--geometry-only"]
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
            extra = generated / "personal"
            extra.mkdir()
            before = sha(generated / "level.json")
            result = subprocess.run(command + ["--output", str(generated)], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertTrue(extra.is_dir())
            self.assertEqual(sha(generated / "level.json"), before)


if __name__ == "__main__":
    unittest.main()
