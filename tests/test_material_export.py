"""Material package publication controls and optional saved-Blender export proof.

python3 tests/test_material_export.py
python3 tests/test_material_export.py --blender
"""

import base64
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import types
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
STUDY = ROOT / "blender/studies/desert-sanctum"
EXPORTER = STUDY / "export.py"
SOURCE = STUDY / "the-buried-gate.blend"
ASSETS = ROOT / "assets/buried-gate"
RUN_BLENDER = "--blender" in sys.argv
if RUN_BLENDER:
    sys.argv.remove("--blender")

# Import the real, Blender-independent publication/parser functions. Geometry
# evaluation is exercised separately in the opt-in test using an actual process.
BPy = types.SimpleNamespace(ops=types.SimpleNamespace(wm=types.SimpleNamespace(open_mainfile=mock.Mock())))
SPEC = importlib.util.spec_from_file_location("material_export", EXPORTER)
EXPORT = importlib.util.module_from_spec(SPEC)
with mock.patch.dict(sys.modules, {"bpy": BPy}):
    SPEC.loader.exec_module(EXPORT)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def inventory(path):
    return {p.relative_to(path).as_posix(): sha(p) for p in path.rglob("*") if p.is_file()}


def package(path, content=b"old generated content"):
    path.mkdir(parents=True, exist_ok=True)
    mesh = path / "meshes/test.glb"
    mesh.parent.mkdir(exist_ok=True)
    mesh.write_bytes(content)
    (path / "level.json").write_text(json.dumps({"version": 5, "generator": EXPORT.GENERATOR,
                                                "files": {"meshes/test.glb": sha(mesh)}}))


def minimal_glb():
    """One textured triangle with genuine geometry, tangents and embedded PNG."""
    chunks = [struct.pack("<9f", 0, 0, 0, 1, 0, 0, 0, 1, 0),
              struct.pack("<9f", 0, 0, 1, 0, 0, 1, 0, 0, 1),
              struct.pack("<6f", 0, 0, 1, 0, 0, 1),
              struct.pack("<12f", *([1, 0, 0, 1] * 3)), struct.pack("<3H", 0, 1, 2)]
    png = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aB1sAAAAASUVORK5CYII=")
    binary = b""
    views = []
    for data in chunks + [png]:
        binary += b"\0" * (-len(binary) % 4)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(data)})
        binary += data
    document = {
        "asset": {"version": "2.0"}, "scene": 0,
        "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
        "buffers": [{"byteLength": len(binary)}], "bufferViews": views,
        "accessors": [{"bufferView": i, "componentType": 5126 if i < 4 else 5123,
                       "count": 3, "type": kind}
                      for i, kind in enumerate(("VEC3", "VEC3", "VEC2", "VEC4", "SCALAR"))],
        "images": [{"bufferView": 5, "mimeType": "image/png"}],
        "textures": [{"source": 0}],
        "materials": [{"pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0}}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "TANGENT": 3},
                                     "indices": 4, "material": 0}]}],
    }
    return document, binary


def glb_bytes(document, binary=None):
    text = json.dumps(document).encode()
    text += b" " * (-len(text) % 4)
    chunks = struct.pack("<II", len(text), 0x4E4F534A) + text
    if binary is not None:
        binary += b"\0" * (-len(binary) % 4)
        chunks += struct.pack("<II", len(binary), 0x004E4942) + binary
    return struct.pack("<III", 0x46546C67, 2, len(chunks) + 12) + chunks


class EmbeddedModelTests(unittest.TestCase):
    def read(self, document, binary):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fixture.glb"
            path.write_bytes(glb_bytes(document, binary))
            return EXPORT.read_glb(path)

    def test_accepts_self_contained_textured_triangle(self):
        document, binary = minimal_glb()
        self.assertEqual(self.read(document, binary), document)
        document["materials"][0].update(doubleSided=False, emissiveFactor=[0, 0, 0])
        self.assertEqual(self.read(document, binary), document)

    def test_rejects_two_sided_and_emissive_materials(self):
        for edit in ({"doubleSided": True}, {"emissiveTexture": {"index": 0}}, {"emissiveFactor": [0, 0.2, 0]}):
            with self.subTest(edit=edit):
                document, binary = minimal_glb()
                document["materials"][0].update(edit)
                with self.assertRaises(ValueError):
                    self.read(document, binary)

    def test_rejects_external_images_buffers_and_unsupported_materials(self):
        original, binary = minimal_glb()
        for mutation in (lambda d: d["images"][0].update(uri="outside.png"),
                         lambda d: d["buffers"][0].update(uri="outside.bin"),
                         lambda d: d["materials"][0].update(alphaMode="BLEND"),
                         lambda d: d.update(extensionsUsed=["KHR_materials_transmission"]),
                         lambda d: d["meshes"][0]["primitives"][0]["attributes"].pop("TANGENT")):
            document = copy.deepcopy(original)
            mutation(document)
            with self.assertRaises(ValueError):
                self.read(document, binary)

    def test_rejects_missing_or_out_of_bounds_embedded_image_payloads(self):
        original, binary = minimal_glb()
        with self.assertRaises(ValueError):
            self.read(original, None)
        for mutation in (lambda d: d["images"][0].pop("bufferView"),
                         lambda d: d["images"][0].update(bufferView=99),
                         lambda d: d["bufferViews"][5].update(byteLength=len(binary) + 1),
                         lambda d: d["buffers"][0].update(byteLength=len(binary) + 4096)):
            document = copy.deepcopy(original)
            mutation(document)
            with self.assertRaises(ValueError):
                self.read(document, binary)


class PublicationTests(unittest.TestCase):
    def invoke(self, source, output, export_side_effect):
        argv = [str(EXPORTER), "--", "--source", str(source), "--output", str(output)]
        with mock.patch.object(sys, "argv", argv), mock.patch.object(EXPORT, "export", side_effect=export_side_effect):
            EXPORT.main()

    def test_only_a_known_previous_gate_package_can_be_upgraded(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            package(output)
            manifest = output / "level.json"
            previous = json.loads(manifest.read_text())
            previous.update(version=4, generator="lauder-buried-gate-v4")
            manifest.write_text(json.dumps(previous))
            EXPORT.validate_output(output)
            previous["generator"] = "another-scene"
            manifest.write_text(json.dumps(previous))
            with self.assertRaisesRegex(ValueError, "unrelated output"):
                EXPORT.validate_output(output)

    def test_unrelated_files_directories_and_symlinks_are_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            output = root / "output"
            package(output)
            before = inventory(output)
            personal = output / "personal.txt"
            personal.write_text("authored work")
            with self.assertRaises(ValueError):
                EXPORT.validate_output(output)
            self.assertEqual(personal.read_text(), "authored work")
            personal.unlink()
            extra = output / "empty-authored-folder"
            extra.mkdir()
            with self.assertRaises(ValueError):
                EXPORT.validate_output(output)
            extra.rmdir()
            linked = root / "linked"
            linked.symlink_to(output, target_is_directory=True)
            with self.assertRaises(ValueError):
                EXPORT.validate_output(linked)
            mesh = output / "meshes/test.glb"
            target = root / "notes.txt"
            mesh.rename(target)
            mesh.symlink_to(target)
            with self.assertRaises(ValueError):
                EXPORT.validate_output(output)
            self.assertTrue(mesh.is_symlink())
            self.assertEqual(inventory(output), before)

    def test_failed_staging_or_final_rename_preserves_previous_package(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source.blend"
            source.write_bytes(b"saved source")
            output = root / "output"
            package(output)
            before = inventory(output)

            def failed(staged, _source, _source_hash):
                package(staged, b"incomplete next package")
                raise ValueError("game marker validation failed")

            with self.assertRaisesRegex(ValueError, "marker validation"):
                self.invoke(source, output, failed)
            self.assertEqual(inventory(output), before)
            replace = EXPORT.os.replace

            def fail_publication(origin, destination):
                if Path(origin).name == "package":
                    raise OSError("simulated publication failure")
                return replace(origin, destination)

            with mock.patch.object(EXPORT.os, "replace", side_effect=fail_publication):
                with self.assertRaisesRegex(OSError, "publication failure"):
                    self.invoke(source, output, lambda staged, _source, _source_hash: package(staged, b"new package"))
            self.assertEqual(inventory(output), before)
            self.assertEqual(source.read_bytes(), b"saved source")

    def test_unrelated_file_added_during_export_is_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source.blend"
            source.write_bytes(b"saved source")
            output = root / "output"
            package(output)
            before = inventory(output)

            def simultaneous_edit(staged, _source, _source_hash):
                package(staged, b"new package")
                (output / "artist-notes.txt").write_text("keep this work")

            with self.assertRaises(ValueError):
                self.invoke(source, output, simultaneous_edit)
            self.assertEqual((output / "artist-notes.txt").read_text(), "keep this work")
            self.assertEqual({k: v for k, v in inventory(output).items() if k != "artist-notes.txt"}, before)

    def test_source_changed_during_export_cannot_publish_a_false_receipt(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source.blend"
            source.write_bytes(b"scene loaded at export start")
            output = root / "output"
            package(output)
            before = inventory(output)

            def simultaneous_save(staged, _source, _source_hash):
                package(staged, b"new package")
                source.write_bytes(b"newly saved scene not loaded by exporter")

            with self.assertRaises(ValueError):
                self.invoke(source, output, simultaneous_save)
            self.assertEqual(inventory(output), before)
            self.assertEqual(source.read_bytes(), b"newly saved scene not loaded by exporter")


class PublishedPackageTests(unittest.TestCase):
    def check_package(self, output):
        manifest = json.loads((output / "level.json").read_text())
        self.assertEqual(manifest["version"], 5)
        self.assertEqual(manifest["generator"], EXPORT.GENERATOR)
        source = manifest["source"]
        self.assertEqual(source["sha256"], sha(SOURCE))
        self.assertEqual(source["exporter_sha256"], sha(EXPORTER))
        self.assertEqual(source["actors_sha256"], sha(STUDY / "actors.py"))
        self.assertEqual(source["geometry_sha256"], sha(STUDY / "geometry.py"))
        self.assertEqual(source["catalog_sha256"], sha(ROOT / "blender/library/catalog.json"))
        self.assertEqual(manifest["files"], {k: v for k, v in inventory(output).items() if k != "level.json"})
        self.assertNotIn(str(ROOT), (output / "level.json").read_text())
        self.assertEqual(set(manifest["lighting"]), {"clear", "warm"})
        for settings in manifest["lighting"].values():
            relative = settings["environment"]
            self.assertEqual(sha(output / relative), sha(ROOT / "blender/library" / relative))
        groups = {entry["id"]: entry["mesh"] for entry in manifest["visuals"]}
        self.assertEqual(len(groups), len(manifest["visuals"]))
        self.assertTrue({"sand", "cliff", "gate", "moon", "sun", "package"} <= groups.keys())
        self.assertEqual(len(set(groups.values())), len(groups), "pickup must have its own mesh")
        for name, mesh in groups.items():
            self.assertEqual(Path(mesh).suffix, ".glb")
            model = EXPORT.read_glb(output / mesh)
            self.assertTrue(model["materials"])
            if name in {"sand", "cliff"}:
                self.assertTrue(model.get("images"), f"{name} must contain its textures")
                self.assertTrue(any("normalTexture" in material for material in model["materials"]))

    def test_published_package_matches_saved_source_exporter_and_embedded_files(self):
        self.check_package(ASSETS)

    @unittest.skipUnless(RUN_BLENDER, "use --blender for actual saved-source export")
    def test_staged_export_preserves_previous_package_on_incompatible_edits(self):
        self.assertIsNotNone(shutil.which("blender"))
        source_hash = sha(SOURCE)
        with tempfile.TemporaryDirectory(prefix="lauder-material-export-test-") as directory:
            output = Path(directory) / "package"
            # Exercise a successful replacement, not just first-time publication.
            package(output)
            command = [ROOT / "scripts/export", "--output", output]
            result = subprocess.run(command, capture_output=True, text=True, timeout=300)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(sha(SOURCE), source_hash)
            self.check_package(output)
            before = inventory(output)
            edits = {
                "perspective camera": "bpy.context.scene.camera.data.type = 'ORTHO'",
                "towards the arch": "bpy.context.scene.camera.rotation_euler = (1.0, 0, 3.14)",
                "camera lens shift": "bpy.context.scene.camera.data.shift_y = .2",
                "camera without roll": (
                    "from mathutils import Matrix\n"
                    "camera = bpy.context.scene.camera\n"
                    "camera.matrix_world = camera.matrix_world @ Matrix.Rotation(.15, 4, 'Z')"),
                "goal, exit and collision markers": (
                    "goal = next(o for o in bpy.context.scene.objects if o.get('game_marker') == 'goal')\n"
                    "del goal['game_marker']"),
                "Two-sided material": (
                    "sand = next(o for o in bpy.context.scene.objects if o.get('game_group') == 'sand')\n"
                    "sand.active_material.use_backface_culling = False"),
            }
            broken = Path(directory) / "broken.blend"
            mutation = Path(directory) / "edit_source.py"
            for error, change in edits.items():
                with self.subTest(error=error):
                    mutation.write_text(
                        "import bpy\n"
                        f"{change}\n"
                        f"bpy.ops.wm.save_as_mainfile(filepath={str(broken)!r}, copy=True, "
                        "compress=True, relative_remap=False)\n")
                    edit = subprocess.run(["blender", "--background", "--factory-startup", "--disable-autoexec",
                                           SOURCE, "--python-exit-code", "1", "--python", mutation],
                                          capture_output=True, text=True, timeout=90)
                    self.assertEqual(edit.returncode, 0, edit.stdout + edit.stderr)
                    failed = subprocess.run([*command, "--source", broken],
                                            capture_output=True, text=True, timeout=300)
                    self.assertNotEqual(failed.returncode, 0)
                    self.assertIn(error, failed.stdout + failed.stderr)
                    self.assertEqual(inventory(output), before)
                    self.assertEqual(sha(SOURCE), source_hash)


if __name__ == "__main__":
    unittest.main()
