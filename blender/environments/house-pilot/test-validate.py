#!/usr/bin/env python3
"""Packing and meaningful mutations of the actual committed house atlas contracts."""
import copy
import importlib.util
import json
import struct
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import validate as v
from png import read, write

spec = importlib.util.spec_from_file_location("house_export", Path(__file__).with_name("export.py"))
export = importlib.util.module_from_spec(spec)
spec.loader.exec_module(export)


class PackingTests(unittest.TestCase):
    def test_face_axes_are_outward_and_density_covers_thin_faces(self):
        box = {"size": [2, 0.005, 3]}
        self.assertEqual(v.face_size(box, 2), [80, 120])
        self.assertEqual(v.face_size(box, 0), [120, 4])
        for normal, a, b in v.FACES:
            cross = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
            self.assertEqual(cross, normal)

    def test_packing_is_deterministic_preserves_every_content_size_and_gutter(self):
        charts = [{"key": str(i), "size": [72 + i % 3, 4 + i % 9]} for i in range(156)]
        dimensions, rects = export.pack(charts)
        self.assertEqual((dimensions, rects), export.pack(list(reversed(charts))))
        self.assertLessEqual(dimensions[0] * dimensions[1] * 4, v.BUDGET)
        for chart in charts:
            self.assertEqual(rects[chart["key"]][2:], chart["size"])
        extents = [(x - 4, y - 4, w + 8, h + 8) for x, y, w, h in rects.values()]
        for index, (x, y, w, h) in enumerate(extents):
            self.assertGreaterEqual(min(x, y), 0)
            self.assertLessEqual(x + w, dimensions[0])
            self.assertLessEqual(y + h, dimensions[1])
            for a, b, c, d in extents[:index]:
                self.assertTrue(x + w <= a or a + c <= x or y + h <= b or b + d <= y)

    def test_large_face_is_not_rescaled_to_pass_the_gate(self):
        with self.assertRaisesRegex(ValueError, "bounded page"):
            export.pack([{"key": "oversize", "size": [2048, 2048]}])
        with self.assertRaisesRegex(ValueError, "8 MiB"):
            export.pack([{"key": "too costly", "size": [1900, 1500]}])

    def test_four_pixel_extrusion_copies_the_nearest_actual_edge(self):
        image = bytearray([10, 20, 30, 255, 40, 50, 60, 255,
                           70, 80, 90, 255, 100, 110, 120, 255])
        page = bytearray(10 * 10 * 4)
        export.extrude(page, 10, image, [4, 4, 2, 2])
        for y in range(10):
            for x in range(10):
                source = (min(1, max(0, y - 4)) * 2 + min(1, max(0, x - 4))) * 4
                self.assertEqual(page[(y * 10 + x) * 4:(y * 10 + x + 1) * 4], image[source:source + 4])


class PayloadTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # A broken baseline must fail here, rather than make every refusal falsely pass.
        v.validate()
        cls.baseline = json.loads((v.OUTPUT / v.MANIFEST).read_text())

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="lauder-house-mutation-")
        self.output = Path(self.temporary.name)
        for name in (v.PAGE, v.MANIFEST, v.GEOMETRY):
            shutil.copyfile(v.OUTPUT / name, self.output / name)
        self.data = copy.deepcopy(self.baseline)

    def tearDown(self):
        self.temporary.cleanup()

    def refuses(self, reason=None):
        (self.output / v.MANIFEST).write_bytes(v.canonical(self.data))
        with self.assertRaisesRegex(ValueError, reason or "."):
            v.validate(self.output)

    def changed_pixel(self, x, y, channel, value):
        w, h, pixels = read(self.output / v.PAGE)
        pixels[(y * w + x) * 4 + channel] = value
        write(self.output / v.PAGE, w, h, pixels)
        self.data["page"]["sha256"] = v.sha(self.output / v.PAGE)

    def test_actual_payload_matches_its_current_geometry_snapshot(self):
        self.assertGreater(v.validate(self.output, v.OUTPUT / v.GEOMETRY)["faces"], 0)

    def test_changed_axis_declaration_rejects_old_pixel_payload(self):
        axes = copy.deepcopy(v.FACES)
        axes[0] = (axes[0][0], [-n for n in axes[0][1]], axes[0][2])
        with patch.object(v, "FACES", axes):
            with self.assertRaisesRegex(ValueError, "Recipe/schema drift"):
                v.validate(self.output)

    def test_out_of_bounds_or_overlapping_gutters_are_rejected(self):
        self.data["boxes"][0]["faces"][0]["rect"][0] = 0
        self.refuses("gutter outside")
        self.data = copy.deepcopy(self.baseline)
        self.data["boxes"][0]["faces"][1]["rect"] = self.data["boxes"][0]["faces"][0]["rect"]
        self.refuses("Overlapping")

    def test_geometry_membership_transform_and_missing_face_are_rejected(self):
        self.data["boxes"][0]["position"][0] += 0.1
        self.refuses("identity/transform/colour")
        self.data = copy.deepcopy(self.baseline)
        self.data["boxes"][0]["faces"].pop()
        self.refuses("Missing face")

    def test_changed_current_layout_is_not_accepted_as_the_baked_layout(self):
        geometry = json.loads((self.output / v.GEOMETRY).read_text())
        geometry["boxes"][0]["position"][0] += 0.1
        path = self.output / "current-layout.json"
        path.write_bytes(v.canonical(geometry))
        with self.assertRaisesRegex(ValueError, "Current layout differs"):
            v.validate(self.output, path)

    def test_fingerprints_page_identity_and_allocation_cannot_drift(self):
        self.data["inputs"][v.TOOLS[0]] = "0" * 64
        self.refuses("tool hash drift")
        self.data = copy.deepcopy(self.baseline)
        self.data["page"]["file"] = "../other.png"
        self.refuses("page identity")
        self.data = copy.deepcopy(self.baseline)
        self.data["rgba8Bytes"] += 4
        self.refuses("Logical texture budget")
        self.data = copy.deepcopy(self.baseline)
        self.data["geometrySHA256"] = "0" * 64
        self.refuses("Geometry snapshot hash")

    def test_density_and_decoded_page_dimensions_are_checked(self):
        self.data["boxes"][0]["faces"][0]["rect"][2] -= 1
        self.refuses("density/scale")
        self.data = copy.deepcopy(self.baseline)
        self.data["page"]["width"] += 4
        self.data["rgba8Bytes"] = self.data["page"]["width"] * self.data["page"]["height"] * 4
        self.refuses("Decoded page dimensions")

    def test_a_rehashed_wrong_gutter_or_nonopaque_surface_is_rejected(self):
        x, y, _, _ = self.data["boxes"][0]["faces"][0]["rect"]
        w, _, pixels = read(self.output / v.PAGE)
        old = pixels[((y - 1) * w + x) * 4]
        self.changed_pixel(x, y - 1, 0, (old + 120) % 256)
        self.refuses("not edge-extruded")
        shutil.copyfile(v.OUTPUT / v.PAGE, self.output / v.PAGE)
        self.data = copy.deepcopy(self.baseline)
        self.changed_pixel(x + 1, y + 1, 3, 0)
        self.refuses("Nonopaque")

    def test_actual_exposure_must_match_exact_blender_float32(self):
        bits = struct.unpack(">I", struct.pack(">f", self.data["capture"]["exposure"]))[0]
        self.data["capture"]["exposure"] = struct.unpack(">f", struct.pack(">I", bits + 1))[0]
        self.refuses("Actual capture exposure mismatch")

    def test_actual_world_lamp_colour_energy_and_direction_must_match(self):
        for name in ("key", "fill"):
            for field, value in (("colour", [1,1,1]), ("energy", 9), ("direction", [0,-1,0])):
                self.data = copy.deepcopy(self.baseline)
                self.data["capture"]["lights"][name][field] = value
                with self.subTest(name=name, field=field): self.refuses("differs from world profile")

    def test_capture_projection_source_and_light_recipe_cannot_be_faked(self):
        self.data["capture"]["sourceAfter"] = "0" * 64
        self.refuses("Capture/source")
        self.data = copy.deepcopy(self.baseline)
        self.data["capture"]["maximumProjectionErrorPixels"] = 0.1
        self.refuses("Capture/source")
        self.data = copy.deepcopy(self.baseline)
        self.data["recipe"]["render"]["key"]["energy"] *= 2
        self.refuses("Recipe/schema drift")


if __name__ == "__main__":
    unittest.main()
