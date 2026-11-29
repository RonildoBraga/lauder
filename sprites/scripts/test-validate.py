#!/usr/bin/env python3
"""Offline image/metadata mutations; no Blender, GPU, Swift compiler or dependency install."""
import copy
import json
from pathlib import Path
import shutil
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch
import zlib

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import png
import validate


def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))


def image_bytes(raw, width=2, height=2, colour=6):
    return (png.SIGNATURE + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, colour, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


class PNGTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lauder-sprite-png-")
        self.addCleanup(temporary.cleanup)
        self.path = Path(temporary.name) / "test.png"

    def test_all_five_row_filters_decode_known_rgba_pixels(self):
        expected = bytearray([10, 20, 30, 40, 50, 60, 70, 80, 15, 25, 35, 45, 55, 65, 75, 85])
        encoded = [
            ([10, 20, 30, 40, 50, 60, 70, 80], [15, 25, 35, 45, 55, 65, 75, 85]),
            ([10, 20, 30, 40, 40, 40, 40, 40], [15, 25, 35, 45, 40, 40, 40, 40]),
            ([10, 20, 30, 40, 50, 60, 70, 80], [5] * 8),
            ([10, 20, 30, 40, 45, 50, 55, 60], [10, 15, 20, 25, 23, 23, 23, 23]),
            ([10, 20, 30, 40, 40, 40, 40, 40], [5] * 8),
        ]
        for filtering, (first, second) in enumerate(encoded):
            with self.subTest(filter=filtering):
                self.path.write_bytes(image_bytes(bytes([filtering] + first + [filtering] + second)))
                self.assertEqual(png.read(self.path), (2, 2, expected))

    def test_crc_truncation_non_rgba_and_decompression_overflow_are_rejected(self):
        valid = image_bytes(bytes([0] * 18))
        variants = [valid[:40], valid[:-1] + bytes([valid[-1] ^ 1]),
                    image_bytes(bytes([0] * 18), colour=2),
                    image_bytes(bytes([0] * 100), width=1, height=1),
                    image_bytes(bytes([5] + [0] * 8 + [0] * 9))]
        for data in variants:
            with self.subTest(bytes=len(data)):
                self.path.write_bytes(data)
                with self.assertRaises(ValueError): png.read(self.path)

    def test_oversized_payload_is_rejected_before_reading(self):
        with self.path.open("wb") as stream:
            stream.seek(64 * 1024 * 1024)
            stream.write(b"x")
        with patch.object(Path, "open", side_effect=AssertionError("must reject before reading")):
            with self.assertRaises(ValueError):
                png.read(self.path)

    def test_incomplete_idat_with_valid_chunk_crc_is_rejected(self):
        header = chunk(b"IHDR", struct.pack(">IIBBBBB", 2, 2, 8, 6, 0, 0, 0))
        self.path.write_bytes(png.SIGNATURE + header + chunk(b"IDAT", zlib.compress(bytes(18))[:-2]) + chunk(b"IEND", b""))
        with self.assertRaises(ValueError): png.read(self.path)

    def test_rgba_roundtrip_and_transparent_bleed_preserve_alpha(self):
        pixels = bytearray(5 * 5 * 4)
        pixels[(2 * 5 + 2) * 4:(2 * 5 + 2) * 4 + 4] = bytes([40, 120, 180, 255])
        bled = png.bleed(5, 5, pixels, 2)
        self.assertEqual(bled[3::4], pixels[3::4])
        self.assertEqual(bled[(2 * 5 + 1) * 4:(2 * 5 + 1) * 4 + 4], bytes([40, 120, 180, 0]))
        png.write(self.path, 5, 5, bled)
        self.assertEqual(png.read(self.path), (5, 5, bled))
        self.assertEqual(png.alpha_bounds(5, 5, bled), [2, 2, 3, 3])


class PilotMutations(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = validate.ROOT / validate.OUTPUT
        cls.baseline = json.loads((cls.source / "mannequin-atlas.json").read_text())

    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lauder-sprite-mutation-")
        self.addCleanup(temporary.cleanup)
        self.output = Path(temporary.name)
        self.data = copy.deepcopy(self.baseline)
        # Only generated fixture copies are writable; source models/recipes stay untouched.
        for page in self.data["pages"]:
            (self.output / page["file"]).write_bytes((self.source / page["file"]).read_bytes())
        self.save()

    def save(self):
        (self.output / "mannequin-atlas.json").write_text(json.dumps(self.data))

    def refuses(self):
        self.save()
        with self.assertRaises((ValueError, OSError)):
            validate.validate(output=self.output)

    def first(self, clip):
        return next(frame for frame in self.data["frames"] if frame["clip"] == clip)

    def test_committed_capture_passes_without_blender(self):
        result = validate.validate(output=self.output)
        self.assertEqual(result["frames"], 208)
        self.assertLessEqual(result["rgba8BaseBytes"], 32 * 1024 * 1024)

    def test_changed_source_or_tool_fingerprint_is_rejected(self):
        self.data["inputs"]["sprites/scripts/Sample.swift"] = "0" * 64
        self.refuses()

    def test_unrelated_navigation_comment_does_not_require_a_blender_bake(self):
        root = self.output / "source"
        recipe = json.loads((validate.ROOT / "sprites/mannequin.json").read_text())
        for name in validate.all_inputs(recipe):
            destination = root / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(validate.ROOT / name, destination)
        layout = root / "apple/sources/gameplay/DungeonLayout.swift"
        layout.write_text(layout.read_text() + "\n// An unrelated layout clarification.\n")
        result = validate.validate(root=root, output=self.output)
        self.assertEqual(result["frames"], 208)
        self.assertNotEqual(validate.sha(layout), self.data["codeProvenance"][
            "apple/sources/gameplay/DungeonLayout.swift"])
        (root / "apple/sources/content/MannequinPose.swift").write_text("changed transformer")
        with self.assertRaisesRegex(ValueError, "Input/tool hash drift"):
            validate.validate(root=root, output=self.output)

    def test_equipment_or_palette_cannot_change_without_a_bake(self):
        self.data["assembly"]["equipment"]["shieldSize"][0] += 0.1
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["assembly"]["palette"]["accent"][0] += 0.1
        self.refuses()

    def test_changed_source_during_capture_is_rejected(self):
        self.data["capture"]["sourceAfter"] = "0" * 64
        self.refuses()

    def test_missing_linked_library_is_rejected(self):
        self.data["capture"]["linkedInputs"] = {}
        self.refuses()

    def test_missing_png_and_lfs_pointer_are_rejected(self):
        page = self.data["pages"][0]
        path = self.output / page["file"]
        path.unlink()
        self.refuses()
        path.write_bytes(b"version https://git-lfs.github.com/spec/v1\n")
        page["sha256"] = validate.sha(path)
        self.refuses()

    def test_png_crc_is_checked_even_if_hash_was_updated(self):
        page = self.data["pages"][0]
        path = self.output / page["file"]
        data = bytearray(path.read_bytes()); data[-1] ^= 1
        path.write_bytes(data)
        page["sha256"] = validate.sha(path)
        self.refuses()

    def test_frame_rectangles_must_be_integer_and_inside_page(self):
        self.data["frames"][0]["rect"][0] = 999999
        self.refuses()

    def test_overlapping_frames_are_rejected(self):
        a, b = [f for f in self.data["frames"] if f["clip"] == "run" and f["direction"] == 0][:2]
        b["page"], b["rect"] = a["page"], a["rect"].copy()
        self.refuses()

    def test_uniform_wrong_heading_pivot_cannot_pass_consistency_alone(self):
        self.data["clips"]["run"]["canvases"][0]["pivot"][0] += 1
        for frame in self.data["frames"]:
            if frame["clip"] == "run" and frame["direction"] == 0:
                frame["pivot"][0] += 1
        self.refuses()

    def test_moved_ground_projected_hand_and_nonfinite_values_are_rejected(self):
        for key, value in (("ground", [0.1, 0, 0]), ("handR", [float("nan"), 0, 0])):
            self.data = copy.deepcopy(self.baseline)
            self.data["frames"][0]["landmarks"][key] = value
            self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["frames"][0]["projectedLandmarks"]["handR"][0] += 1
        self.refuses()

    def test_missing_direction_and_duplicate_frame_are_rejected(self):
        self.data["frames"].pop()
        self.data["capture"]["frameCount"] = len(self.data["frames"])
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["frames"][1] = self.data["frames"][0].copy()
        self.refuses()

    def test_phase_zero_alias_endpoint_and_pose_time_are_verified(self):
        self.data["clips"]["slash"]["phases"]["active"][0]["sample"] = 5
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.first("slash")["poseTime"] += 0.01
        self.refuses()

    def test_run_cycle_and_root_motion_cannot_drift(self):
        self.first("run")["cycle"] += 0.1
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["maximumNormalisedRootXZ"] = 0.1
        self.refuses()

    def test_unbounded_pages_and_output_path_escape_are_rejected(self):
        self.data["pages"][0]["size"][0] = 4096
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["pages"][0]["file"] = "../outside.png"
        self.refuses()


if __name__ == "__main__":
    unittest.main()
