"""Portable checks for source provenance, file integrity and safe restoration."""

import copy
import hashlib
import importlib.machinery
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
LOADER = importlib.machinery.SourceFileLoader("asset_intake", str(ROOT / "scripts/assets"))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
INTAKE = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(INTAKE)


class LibraryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = json.loads((ROOT / "blender/library/catalog.json").read_text())

    def test_approved_sources_match_pins_and_actual_headers(self):
        INTAKE.validate_catalog(self.catalog)
        for asset in self.catalog["assets"]:
            with self.subTest(asset=asset["id"]):
                for entry in asset["files"]:
                    path = INTAKE.safe_path(ROOT, entry["path"])
                    INTAKE.verify_file(path, entry)
                    self.assertEqual(INTAKE.digest(path, "md5"), entry["source_md5"])
                if asset["kind"] == "model":
                    INTAKE.verify_model(asset, ROOT)

    def test_material_maps_have_consistent_roles_and_colour_spaces(self):
        for asset in self.catalog["assets"]:
            entries = {entry["path"]: entry for entry in asset["files"]}
            for role, path in asset.get("maps", {}).items():
                with self.subTest(asset=asset["id"], role=role):
                    entry = entries[path]
                    self.assertEqual(entry["role"], role)
                    self.assertEqual(entry["color_space"], "sRGB" if role == "base_color" else "Non-Color")
                    if role == "normal":
                        self.assertEqual(entry["normal_convention"], "OpenGL +Y")
            if asset["kind"] == "hdri":
                entry = entries[asset["path"]]
                self.assertEqual(entry["role"], "environment")
                self.assertEqual(entry["color_space"], "Linear")
                self.assertEqual(entry["projection"], "equirectangular")
                width, height = entry["resolution"]
                self.assertEqual(width, height * 2)

    def test_runtime_maps_match_approved_sources_and_recorded_pngs(self):
        sources = {entry["path"]: entry for asset in self.catalog["assets"] for entry in asset["files"]
                   if entry["role"] in {"base_color", "normal", "roughness", "metallic", "arm"}}
        directory = ROOT / "blender/library/runtime-textures"
        records = json.loads((directory / "provenance.json").read_text())["assets"]
        self.assertCountEqual((record["source"] for record in records), sources.keys())
        for record in records:
            with self.subTest(path=record["path"]):
                source = sources[record["source"]]
                self.assertEqual(record["source_sha256"], source["sha256"])
                self.assertEqual(record["source_resolution"], source["resolution"])
                self.assertEqual(record["color_space"], source["color_space"])
                path = INTAKE.safe_path(ROOT, record["path"])
                self.assertEqual(path, directory / (Path(record["source"]).stem + "_runtime.png"))
                self.assertEqual(INTAKE.digest(path), record["sha256"])
                self.assertLessEqual(max(record["resolution"]), 1024)
                self.assertEqual(record["bit_depth"], 8)
                self.assertEqual(INTAKE.image_info(path), {"resolution": record["resolution"], "bit_depth": 8})

    def test_catalog_rejects_missing_licence_and_unpinned_maps(self):
        altered = copy.deepcopy(self.catalog)
        altered["assets"][0]["license"] = "unknown"
        with self.assertRaisesRegex(ValueError, "provenance"):
            INTAKE.validate_catalog(altered)
        altered = copy.deepcopy(self.catalog)
        material = next(a for a in altered["assets"] if a["kind"] == "material")
        material["maps"]["base_color"] = "unreviewed.jpg"
        with self.assertRaisesRegex(ValueError, "not pinned"):
            INTAKE.validate_catalog(altered)

    def test_rejects_paths_outside_source_and_external_download_hosts(self):
        altered = copy.deepcopy(self.catalog)
        altered["assets"][0]["files"][0]["path"] = "../outside.jpg"
        with self.assertRaisesRegex(ValueError, "unsafe relative path"):
            INTAKE.validate_catalog(altered)
        altered = copy.deepcopy(self.catalog)
        altered["assets"][0]["files"][0]["url"] = "https://example.com/asset.jpg"
        with self.assertRaisesRegex(ValueError, "official asset URL"):
            INTAKE.validate_catalog(altered)

    def test_cache_restores_exact_bytes_without_network_or_source_replacement(self):
        data = b"approved source fixture"
        entry = {"path": "blender/library/sources/fixture/source.bin", "bytes": len(data),
                 "sha256": hashlib.sha256(data).hexdigest()}
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cache = root / "cache"
            cache.mkdir()
            cached = cache / entry["sha256"]
            cached.write_bytes(data)
            with mock.patch.object(INTAKE.urllib.request, "urlopen", side_effect=AssertionError("network used")):
                self.assertEqual(INTAKE.fetch_file(entry, root, cache, offline=True), "restored")
                target = root / entry["path"]
                self.assertEqual(target.read_bytes(), data)
                self.assertNotEqual(target.stat().st_ino, cached.stat().st_ino)
                self.assertEqual(INTAKE.fetch_file(entry, root, cache, offline=True), "present")
                target.write_bytes(b"changed by artist")
                with self.assertRaisesRegex(ValueError, "mismatch"):
                    INTAKE.fetch_file(entry, root, cache, offline=True)
                self.assertEqual(target.read_bytes(), b"changed by artist")
                self.assertEqual(cached.read_bytes(), data)

    def test_corrupt_or_missing_cache_fails_without_publishing(self):
        data = b"approved"
        entry = {"path": "blender/library/sources/fixture/source.bin", "bytes": len(data),
                 "sha256": hashlib.sha256(data).hexdigest()}
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cache = root / "cache"
            cache.mkdir()
            with self.assertRaisesRegex(ValueError, "not cached"):
                INTAKE.fetch_file(entry, root, cache, offline=True)
            (cache / entry["sha256"]).write_bytes(b"corrupt!")
            with self.assertRaisesRegex(ValueError, "mismatch"):
                INTAKE.fetch_file(entry, root, cache, offline=True)
            self.assertFalse((root / entry["path"]).exists())

    def test_symlink_components_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "actual").mkdir()
            (root / "linked").symlink_to(root / "actual", target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "symlink"):
                INTAKE.safe_path(root, "linked/source.png")

    def test_image_metadata_mismatch_is_detected_even_with_matching_hash(self):
        # A header fixture isolates metadata validation from checksum validation.
        data = (b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR"
                + struct.pack(">II", 2, 4) + bytes([8, 2, 0, 0, 0]) + b"\x00" * 4)
        entry = {"path": "fixture.png", "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
                 "resolution": [4, 2], "bit_depth": 8}
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fixture.png"
            path.write_bytes(data)
            with self.assertRaisesRegex(ValueError, "resolution mismatch"):
                INTAKE.verify_file(path, entry)

    def test_gltf_cannot_reference_unlisted_external_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "model.gltf"
            path.write_text(json.dumps({"asset": {"version": "2.0"}, "meshes": [{}],
                                        "images": [{"uri": "https://example.com/image.jpg"}]}))
            asset = {"id": "fixture", "path": "model.gltf", "files": []}
            with self.assertRaises(ValueError):
                INTAKE.verify_model(asset, root)


if __name__ == "__main__":
    unittest.main()
