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
EXPORTER = ROOT / "blender/library/export.py"
SOURCE = ROOT / "blender/library/lookdev.blend"
ASSETS = ROOT / "assets/desert-lookdev"
RUN_BLENDER = "--blender" in sys.argv
if RUN_BLENDER:
    sys.argv.remove("--blender")

# Import the real, Blender-independent publication/parser functions. Geometry
# evaluation is exercised separately in the opt-in test using an actual process.
BPy = types.SimpleNamespace(ops=types.SimpleNamespace(wm=types.SimpleNamespace(open_mainfile=mock.Mock())))
SPEC = importlib.util.spec_from_file_location("material_export", EXPORTER)
EXPORT = importlib.util.module_from_spec(SPEC)
with mock.patch.dict(sys.modules, {"bpy": BPy, "mathutils": types.SimpleNamespace(Matrix=None)}):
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
    (path / "level.json").write_text(json.dumps({"version": 3, "generator": EXPORT.GENERATOR,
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
                raise ValueError("authored UV validation failed")

            with self.assertRaisesRegex(ValueError, "UV validation"):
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
    def test_published_package_matches_saved_source_exporter_and_embedded_files(self):
        manifest = json.loads((ASSETS / "level.json").read_text())
        self.assertEqual(manifest["version"], 3)
        self.assertEqual(manifest["generator"], EXPORT.GENERATOR)
        self.assertEqual(manifest["source"]["sha256"], sha(SOURCE))
        self.assertEqual(manifest["source"]["exporter_sha256"], sha(EXPORTER))
        self.assertEqual(manifest["source"]["prototype_exporter_sha256"], sha(ROOT / "blender/prototype/export.py"))
        self.assertEqual(manifest["source"]["catalog_sha256"], sha(ROOT / "blender/library/catalog.json"))
        self.assertEqual(manifest["files"], {k: v for k, v in inventory(ASSETS).items() if k != "level.json"})
        self.assertNotIn(str(ROOT), (ASSETS / "level.json").read_text())
        for visual in manifest["visuals"]:
            model = EXPORT.read_glb(ASSETS / visual["mesh"])
            self.assertTrue(model["materials"])
            if visual["id"] == "desert-static":
                self.assertTrue(model.get("images"), "static environment must contain its textures")
        self.assertTrue({"package", "package_band"} <= {v["id"] for v in manifest["visuals"]},
                        "collectible visuals must remain individually hideable")
        for settings in manifest["lighting"].values():
            relative = settings["environment"]
            self.assertEqual(sha(ASSETS / relative), sha(SOURCE.parent / relative))


class SavedBlenderTests(unittest.TestCase):
    @unittest.skipUnless(RUN_BLENDER, "use --blender for actual saved-source export")
    def test_actual_export_embeds_materials_records_hashes_and_does_not_save_source(self):
        self.assertIsNotNone(shutil.which("blender"))
        self.assertTrue(SOURCE.is_file(), "build the saved material lookdev scene first")
        source_hash = sha(SOURCE)
        with tempfile.TemporaryDirectory(prefix="lauder-material-export-test-") as directory:
            output = Path(directory) / "package"
            command = ["blender", "--background", "--factory-startup", "--python-exit-code", "1",
                       "--python", str(EXPORTER), "--", "--source", str(SOURCE), "--output", str(output)]
            result = subprocess.run(command, capture_output=True, text=True, timeout=240)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(sha(SOURCE), source_hash)
            manifest = json.loads((output / "level.json").read_text())
            self.assertEqual(manifest["version"], 3)
            self.assertEqual(manifest["source"]["sha256"], source_hash)
            self.assertEqual(manifest["source"]["exporter_sha256"], sha(EXPORTER))
            self.assertEqual(manifest["source"]["prototype_exporter_sha256"], sha(ROOT / "blender/prototype/export.py"))
            self.assertEqual(manifest["source"]["catalog_sha256"], sha(ROOT / "blender/library/catalog.json"))
            self.assertEqual(manifest["files"], {k: v for k, v in inventory(output).items() if k != "level.json"})
            self.assertNotIn(str(ROOT), (output / "level.json").read_text())
            self.assertEqual(set(manifest["lighting"]), {"clear", "warm"})
            for settings in manifest["lighting"].values():
                self.assertIn(settings["environment"], manifest["files"])
            self.assertTrue(manifest["visuals"])
            for visual in manifest["visuals"]:
                path = output / visual["mesh"]
                self.assertEqual(path.suffix, ".glb")
                model = EXPORT.read_glb(path)
                self.assertTrue(model["materials"])
                if visual["id"] == "desert-static":
                    self.assertTrue(model.get("images"), "static environment must contain its textures")
                    self.assertTrue(any("normalTexture" in material for material in model["materials"]))
            # Reject incompatible Blender edits before replacing the last usable package.
            before = inventory(output)
            edits = {
                "needs authored UV0": (
                    "obj = next(o for o in bpy.data.collections['Room'].objects "
                    "if o.type == 'MESH' and o.data.uv_layers)\n"
                    "for layer in list(obj.data.uv_layers):\n"
                    "    obj.data.uv_layers.remove(layer)\n"),
                "Two-sided GLB materials": (
                    "bpy.data.objects['package'].active_material.use_backface_culling = False\n"),
            }
            broken = Path(directory) / "broken.blend"
            mutation = Path(directory) / "edit_source.py"
            changed_command = command.copy()
            changed_command[changed_command.index("--source") + 1] = str(broken)
            for error, change in edits.items():
                with self.subTest(error=error):
                    mutation.write_text(
                        "import bpy\n"
                        f"bpy.ops.wm.open_mainfile(filepath={str(SOURCE)!r})\n"
                        f"{change}"
                        f"bpy.ops.wm.save_as_mainfile(filepath={str(broken)!r}, compress=True)\n")
                    edit = subprocess.run(command[:6] + [str(mutation)], capture_output=True, text=True, timeout=90)
                    self.assertEqual(edit.returncode, 0, edit.stdout + edit.stderr)
                    failed = subprocess.run(changed_command, capture_output=True, text=True, timeout=240)
                    self.assertNotEqual(failed.returncode, 0)
                    self.assertIn(error, failed.stdout + failed.stderr)
                    self.assertEqual(inventory(output), before)
                    self.assertEqual(sha(SOURCE), source_hash)


if __name__ == "__main__":
    unittest.main()
