#!/usr/bin/env python3
"""Synthetic raster/protocol controls; Mac also verifies ImageIO's real row/crop convention."""
import importlib.machinery
import importlib.util
import json
import hashlib
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from png import write


def module(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    result = importlib.util.module_from_spec(spec)
    loader.exec_module(result)
    return result


oracle = module("sprite_oracle_test", HERE / "verify-card.py")
host = module("sprite_host_test", ROOT / "apple/scripts/sprite-probe")


class RasterTests(unittest.TestCase):
    def setUp(self):
        self.shape = {(x, y) for x in range(10, 30) for y in range(10, 16)}
        self.shape |= {(x, y) for x in range(10, 15) for y in range(16, 32)}

    def test_exact_mask_and_two_pixel_translation_pass_without_fitting(self):
        self.assertTrue(oracle.compare_masks(self.shape, self.shape)["accepted"])
        moved = {(x + 2, y) for x, y in self.shape}
        self.assertTrue(oracle.compare_masks(self.shape, moved)["accepted"])

    def test_three_pixel_translation_and_diagonal_beyond_two_pixels_fail(self):
        for dx, dy in [(3, 0), (0, -3), (2, 2)]:
            moved = {(x + dx, y + dy) for x, y in self.shape}
            verdict = oracle.compare_masks(self.shape, moved)
            self.assertFalse(verdict["accepted"])
            self.assertEqual(verdict["reason"], "alpha_registration")

    def test_missing_flipped_and_stale_masks_fail_with_raster_reasons(self):
        missing = oracle.compare_masks(self.shape, set())
        self.assertEqual(missing["reason"], "sprite_missing")
        for wrong in [{(x, 42 - y) for x, y in self.shape},
                      {(x, y) for x in range(10, 15) for y in range(10, 32)}]:
            verdict = oracle.compare_masks(self.shape, wrong)
            self.assertFalse(verdict["accepted"])
            self.assertEqual(verdict["reason"], "alpha_registration")

    def test_rgb_threshold_cannot_count_dark_background_as_card(self):
        crop = [5, 6, 3, 1]
        rgba = bytes([30, 35, 40, 255, 255, 255, 255, 255, 255, 0, 0, 255])
        self.assertEqual(oracle.actual_mask((crop, rgba)), {(6, 6)})

    def test_canonical_alpha_uses_fixed_ground_pivot_and_scale(self):
        page = bytearray(4 * 4 * 4)
        page[(1 * 4 + 2) * 4 + 3] = 255
        frame = {"rect": [0, 0, 4, 4], "pivot": [1, 3]}
        self.assertEqual(oracle.expected_mask(frame, (4, 4, page), [11, 23], 1, [0, 0, 30, 30]),
                         {(12, 21)})

    def test_float_serialization_tolerance_does_not_accept_changed_metadata(self):
        self.assertTrue(oracle.metadata_equal({"p": [27.0000059]}, {"p": [27.000006]}))
        self.assertFalse(oracle.metadata_equal({"p": [27.1]}, {"p": [27.0]}))

    def test_actual_reflection_uses_uv_corners_instead_of_decomposed_scale_sign(self):
        sprite = {"uvScale": [1, 1], "uvCorners": [[0, 0], [1, 0], [0, 1], [1, 1]],
                  "uvDeterminant": 1, "uvConvention": oracle.UV_CONVENTION}
        frame = {"rect": [0, 0, 24, 28]}
        page = {"size": [24, 28]}
        oracle.verify_uv_corners(sprite, frame, page, reflected=True)
        with self.assertRaisesRegex(ValueError, "actual_uv_determinant"):
            oracle.verify_uv_corners({**sprite, "uvDeterminant": -1}, frame, page, reflected=True)
        normal = {**sprite, "uvCorners": [[0, 1], [1, 1], [0, 0], [1, 0]], "uvDeterminant": -1}
        oracle.verify_uv_corners(normal, frame, page)
        with self.assertRaisesRegex(ValueError, "actual_uv_corners"):
            oracle.verify_uv_corners(sprite, frame, page)
        with self.assertRaisesRegex(ValueError, "actual_uv_convention"):
            oracle.verify_uv_corners({**normal, "uvConvention": "unspecified"}, frame, page)

    def test_ready_epoch_pass_and_fixture_must_be_fresh(self):
        ready = {"version": 1, "state": "ready", "epoch": 4, "pass": "alpha",
                 "fixture": {"ordinal": 1}, "ruleClock": 0, "initialRuleClock": 0}
        host.validate_ready(ready, 4)
        for key, value in [("epoch", 3), ("pass", "context"), ("ruleClock", 1)]:
            with self.assertRaises(ValueError):
                host.validate_ready({**ready, key: value}, 4)

    def test_monolithic_and_split_debug_code_are_bound_and_release_resources_do_not_count(self):
        with tempfile.TemporaryDirectory(prefix="lauder-probe-code-") as temporary:
            root = Path(temporary)
            monolithic = root / "monolithic.app"
            monolithic.mkdir()
            (monolithic / "Lauder").write_bytes(b"debug-code LauderSpriteProbe")
            hashes, found = host.debug_code(monolithic, "Lauder")
            self.assertEqual(found, ["Lauder"])
            self.assertEqual(set(hashes), {"Lauder"})
            split = root / "split.app"
            split.mkdir()
            (split / "Lauder").write_bytes(b"launcher-stub")
            (split / "Lauder.debug.dylib").write_bytes(b"debug-code LauderSpriteProbe")
            hashes, found = host.debug_code(split, "Lauder")
            self.assertEqual(found, ["Lauder.debug.dylib"])
            self.assertEqual(set(hashes), {"Lauder", "Lauder.debug.dylib"})
            host.installed_code_matches(split, hashes)
            (split / "Lauder.debug.dylib").write_bytes(b"different-debug-code LauderSpriteProbe")
            with self.assertRaisesRegex(ValueError, "Installed app code differs"):
                host.installed_code_matches(split, hashes)
            release = root / "release.app"
            release.mkdir()
            (release / "Lauder").write_bytes(b"release-code-without-probe")
            (release / "resource.json").write_bytes(b"LauderSpriteProbe")
            (release / "unrelated.dylib").write_bytes(b"LauderSpriteProbe")
            with self.assertRaisesRegex(ValueError, "does not contain the Debug"):
                host.debug_code(release, "Lauder")

    def test_actual_viewport_must_fit_screenshot_and_keep_fixed_camera(self):
        ready = {"camera": {"viewportRectPoints": [4, 6, 100, 50], "displayScale": 2,
                            "viewportAspect": 2, "orthographicHeight": 14.998108857}}
        self.assertEqual(oracle.viewport(ready, [220, 120]), [8, 12, 200, 100])
        with self.assertRaisesRegex(ValueError, "viewport_outside_screenshot"):
            oracle.viewport(ready, [200, 100])
        ready["camera"]["orthographicHeight"] = 12
        with self.assertRaisesRegex(ValueError, "camera_span"):
            oracle.viewport(ready, [220, 120])

    def test_coverage_cannot_substitute_duplicates_for_another_floor_or_heading(self):
        results = []
        for clip in ["idle", "run", "slash"]:
            for direction in range(8):
                for level in [-1, 0, 1]:
                    results.append({"fixture": {"clip": clip, "direction": direction, "level": level,
                        "fault": "none", "negativeExpected": False,
                        "frameID": f"{clip}.d{direction}.s{0 if clip == 'idle' else 6}"}})
        for fault in ["missing", "flipped", "stale"]:
            results.append({"fixture": {"clip": "slash", "direction": 2, "level": 0,
                "fault": fault, "negativeExpected": True, "frameID": "slash.d2.s6"}})
        oracle.verify_coverage(results)
        with self.assertRaisesRegex(ValueError, "calibration_coverage"):
            oracle.verify_coverage([results[1], *results[1:]])


@unittest.skipUnless(platform.system() == "Darwin", "ImageIO helper requires the macOS SDK")
class NativePixelsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix="lauder-sprite-pixels-")
        cls.folder = Path(cls.temporary.name)
        cls.binary = cls.folder / "ProbePixels"
        result = subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                                 str(HERE / "ProbePixels.swift"), "-o", str(cls.binary)],
                                capture_output=True, text=True, timeout=90)
        if result.returncode:
            raise AssertionError(result.stderr)

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def test_asymmetric_corner_colours_and_crop_preserve_top_left_rows(self):
        png = self.folder / "corners.png"
        colours = [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255,
                   255, 255, 0, 255, 255, 0, 255, 255, 0, 255, 255, 255]
        write(png, 3, 2, bytearray(colours))
        prefix = self.folder / "crop"
        result = subprocess.run([str(self.binary), str(png), str(prefix), "1", "0", "2", "2"],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(Path(str(prefix) + ".rgba").read_bytes(), bytes(colours[4:12] + colours[16:24]))
        record = json.loads(Path(str(prefix) + ".json").read_text())
        self.assertEqual(record["imageSize"], [3, 2])
        self.assertEqual(record["crop"], [1, 0, 2, 2])

    def test_crop_outside_image_and_existing_outputs_are_rejected(self):
        png = self.folder / "small.png"
        write(png, 2, 2, bytearray([255] * 16))
        prefix = self.folder / "invalid"
        bad = subprocess.run([str(self.binary), str(png), str(prefix), "1", "0", "2", "2"],
                             capture_output=True, timeout=10)
        self.assertNotEqual(bad.returncode, 0)
        prefix = self.folder / "info"
        args = [str(self.binary), str(png), str(prefix), "--info"]
        self.assertEqual(subprocess.run(args, capture_output=True, timeout=10).returncode, 0)
        self.assertNotEqual(subprocess.run(args, capture_output=True, timeout=10).returncode, 0)

    def test_complete_native_decode_oracle_rejects_all_three_raster_negatives(self):
        for fault, white_context in [("none", False), ("none", True), ("missing", False),
                                     ("flipped", False), ("stale", False)]:
            folder = self.folder / ("complete-" + fault + ("-white" if white_context else ""))
            folder.mkdir()
            level = -1 if fault == "none" else 0
            elevation = level * 3
            camera = {"eye": [20.489737, 21.139818 + elevation, 20.489737],
                      "target": [0, 0.85 + elevation, 0],
                      "orthographicHeight": 14.998108857, "fieldOfView": 24,
                      "viewportRectPoints": [0, 0, 300, 200], "displayScale": 1,
                      "viewportAspect": 1.5}
            reference = {"ground": [0, elevation, 0],
                         "right": [2 ** -0.5 / 2, elevation, -2 ** -0.5 / 2],
                         "up": [0, 0.5 + elevation, 0]}
            clip, direction, sample = ("idle", 0, 0) if fault == "none" else ("slash", 2, 6)
            frame = {"id": f"{clip}.d{direction}.s{sample}", "clip": clip, "direction": direction,
                     "sample": sample,
                     "page": 0, "rect": [0, 0, 24, 28], "pivot": [12, 24],
                     "alphaBounds": [4, 4, 20, 24], "projectedLandmarks": {}}
            fixture = {"ordinal": 0, "id": "idle-d0-l-1" if fault == "none" else "fixture",
                       "clip": clip, "direction": direction,
                       "level": level, "frameID": frame["id"], "fault": fault,
                       "negativeExpected": fault != "none"}
            ppm = 200 / camera["orthographicHeight"]
            base = {"version": 1, "state": "ready", "fixture": fixture, "frame": frame,
                    "camera": camera, "reference": reference, "initialRuleClock": 0,
                    "ruleClock": 0, "pixelsPerMetre": ppm}
            fiducial = bytearray([20, 20, 20, 255] * 300 * 200)
            ground = None
            for channel, (name, point) in enumerate(reference.items()):
                px, py = oracle.projected(point, base, [0, 0, 300, 200])
                x, y = round(px - 0.5), round(py - 0.5)
                if name == "ground": ground = [x + 0.5, y + 0.5]
                for dy in [-1, 0, 1]:
                    for dx in [-1, 0, 1]:
                        index = ((y + dy) * 300 + x + dx) * 4
                        fiducial[index:index + 4] = bytes([255 if i == channel else 0 for i in range(3)] + [255])
            page = bytearray(24 * 28 * 4)
            shape = {(x, y) for x in range(4, 20) for y in range(4, 10)}
            shape |= {(x, y) for x in range(4, 10) for y in range(10, 24)}
            for x, y in shape: page[(y * 24 + x) * 4:(y * 24 + x) * 4 + 4] = bytes([40, 150, 160, 255])
            page_file = folder / "page.png"
            write(page_file, 24, 28, page)
            page_info = {"file": page_file.name, "size": [24, 28],
                         "sha256": hashlib.sha256(page_file.read_bytes()).hexdigest()}
            base["page"] = page_info
            base["sprite"] = {"enabled": fault != "missing", "boundFrame": frame["id"] if fault != "stale" else "idle.d2.s0",
                              "page": 0, "pageHash": page_info["sha256"], "ground": [0, elevation, 0],
                              "uvOffset": [0, 0], "uvScale": [1, 1],
                              "uvCorners": [[0, 0], [1, 0], [0, 1], [1, 1]] if fault == "flipped"
                              else [[0, 1], [1, 1], [0, 0], [1, 0]],
                              "uvDeterminant": 1 if fault == "flipped" else -1,
                              "uvConvention": oracle.UV_CONVENTION}
            atlas = folder / "atlas.json"
            atlas.write_text(json.dumps({"frames": [frame], "pages": [page_info], "pixelsPerMetre": ppm}))
            expected = oracle.expected_mask(frame, (24, 28, page), ground, 1, [0, 0, 300, 200])
            actual = expected
            if fault == "missing": actual = set()
            if fault == "flipped":
                actual = {(x, round(2 * ground[1] - 2 * frame["pivot"][1] + 27) - y) for x, y in expected}
            if fault == "stale": actual = {(x, y) for x, y in expected if x < ground[0] - 2}
            alpha = bytearray([20, 20, 20, 255] * 300 * 200)
            for x, y in actual:
                alpha[(y * 300 + x) * 4:(y * 300 + x) * 4 + 4] = bytes([255] * 4)
            context = bytearray(alpha)
            if not white_context:
                for x, y in actual:
                    context[(y * 300 + x) * 4:(y * 300 + x) * 4 + 4] = bytes([40, 150, 160, 255])
            captures = []
            for epoch, name in enumerate(["fiducials", "alpha", "context"]):
                path = folder / (name + ".png")
                write(path, 300, 200, fiducial if name == "fiducials" else context if name == "context" else alpha)
                captures.append({"ready": {**base, "epoch": epoch, "pass": name}, "png": str(path),
                                 "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
            if white_context:
                with self.assertRaisesRegex(ValueError, "context_colour_return"):
                    oracle.verify_fixture(atlas, captures, self.binary, folder / "verification")
                colour = json.loads((folder / "verification/context-colour.json").read_text())
                self.assertEqual(colour["matches"], 0)
                self.assertGreaterEqual(colour["whitePixels"], 4)
            else:
                result = oracle.verify_fixture(atlas, captures, self.binary, folder / "verification")
                self.assertTrue(result["passed"])
                self.assertEqual(result["raster"]["accepted"], fault == "none")
                if fault == "none":
                    self.assertGreaterEqual(result["contextColourReturn"]["matches"], 4)


if __name__ == "__main__":
    unittest.main()
