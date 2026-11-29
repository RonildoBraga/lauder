#!/usr/bin/env python3
"""Synthetic raster/protocol controls; Mac also verifies ImageIO's real row/crop convention."""
import importlib.machinery
import importlib.util
import json
import hashlib
import copy
import math
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from png import read, write


def module(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    result = importlib.util.module_from_spec(spec)
    loader.exec_module(result)
    return result


oracle = module("sprite_oracle_test", HERE / "verify-card.py")
host = module("sprite_host_test", ROOT / "apple/scripts/sprite-probe")


def mesh_ready(frame, atlas, fault="none", ground=None):
    ground = ground or [0, 0, 0]
    flat = fault == "flat"
    positions, indices = oracle.source_geometry(frame)
    if flat:
        positions = [[-.5, -.5, 0], [.5, -.5, 0], [-.5, .5, 0], [.5, .5, 0]]
        indices = [0, 1, 2, 2, 1, 3]
    yaw, pitch = (math.radians(atlas["camera"][key]) for key in ("yawDegrees", "pitchDegrees"))
    right = [math.cos(yaw), 0, -math.sin(yaw)]
    up = [-math.sin(yaw) * math.sin(pitch), math.cos(pitch), -math.cos(yaw) * math.sin(pitch)]
    raw, world = [], []
    for p in positions:
        px = oracle.dot(p, right) * atlas["pixelsPerMetre"] + frame["pivot"][0]
        py = frame["pivot"][1] - oracle.dot(p, up) * atlas["pixelsPerMetre"]
        raw.append([px / frame["rect"][2], py / frame["rect"][3] if fault == "flipped"
                    else 1 - py / frame["rect"][3]])
        world.append([v + g for v, g in zip(p, ground)])
    if flat:
        raw = [[0, 0], [1, 0], [0, 1], [1, 1]]
        world = []
        for p in positions:
            x = (frame["rect"][2] * (p[0] + .5) - frame["pivot"][0]) / atlas["pixelsPerMetre"]
            y = (frame["pivot"][1] - frame["rect"][3] * (.5 - p[1])) / atlas["pixelsPerMetre"] / math.cos(pitch)
            world.append([ground[0] + x * math.cos(yaw), ground[1] + y, ground[2] - x * math.sin(yaw)])
    page = atlas["pages"][frame["page"]]
    offset = [frame["rect"][0] / page["size"][0], frame["rect"][1] / page["size"][1]]
    scale = [frame["rect"][2] / page["size"][0], frame["rect"][3] / page["size"][1]]
    mapped = [[o + v * s for o, v, s in zip(offset, uv, scale)] for uv in raw]
    mesh = {"positions": positions, "rawUVs": raw, "mappedUVs": mapped, "indices": indices,
            "worldPositions": world}
    mesh["sha256"] = oracle.geometry_hash(mesh)
    sprite = {"enabled": fault != "missing", "boundFrame": frame["id"], "page": frame["page"],
              "pageHash": page["sha256"], "ground": ground, "uvOffset": offset, "uvScale": scale,
              "uvConvention": oracle.UV_CONVENTION,
              "geometryMode": "flat-card-control" if flat else "depth-mesh",
              "meshFrame": "flat-control" if flat else frame["id"],
              "meshVertexCount": len(positions), "meshTriangleCount": len(indices) // 3,
              "meshSHA256": mesh["sha256"]}
    return {"mesh": mesh, "sprite": sprite, "reference": {"ground": ground},
            "fixture": {"fault": fault}}


def source_boxes():
    # An authored box count with nonidentity quaternion and nonuniform dimensions makes
    # source geometry, joint orientation and source/world conversion mutations observable.
    return [{"name": f"source-{i}", "position": [.01 * i, .2 + .06 * i, -.1],
             "rotation": [0, math.sin(.17), 0, math.cos(.17)], "size": [.1, .15, .08],
             "colour": [.2, .5, .6]} for i in range(21)]


def synthetic_capture(folder, fault="none", cover="none", white_context=False, bad_depth=False):
    """Protocol/raster fixtures, not evidence that a renderer submitted these pixels."""
    folder.mkdir()
    level = -1 if fault == "none" and cover == "none" else 0
    elevation = level * 3
    camera = {"eye": [20.489737, 21.139818 + elevation, 20.489737],
              "target": [0, .85 + elevation, 0], "orthographicHeight": 14.998108857,
              "fieldOfView": 24, "viewportRectPoints": [0, 0, 300, 200], "displayScale": 1,
              "viewportAspect": 1.5}
    reference = {"ground": [0, elevation, 0], "right": [2 ** -.5 / 2, elevation, -2 ** -.5 / 2],
                 "up": [0, .5 + elevation, 0]}
    if fault == "flat" or cover != "none":
        clip, direction, sample = "run", 3, 6
    elif fault == "none":
        clip, direction, sample = "idle", 0, 0
    else:
        clip, direction, sample = "slash", 2, 6
    frame = {"id": f"{clip}.d{direction}.s{sample}", "clip": clip, "direction": direction,
             "sample": sample, "page": 0, "rect": [0, 0, 24, 28], "crop": [2, 3, 24, 28],
             "pivot": [12, 24], "alphaBounds": [4, 4, 20, 24], "projectedLandmarks": {},
             "boxes": source_boxes()}
    fixture = {"ordinal": 1 if cover != "none" else 0, "id": f"{clip}-d{direction}-l{level}",
               "clip": clip, "direction": direction, "level": level, "frameID": frame["id"],
               "fault": fault, "negativeExpected": fault != "none", "cover": cover}
    ppm = 200 / camera["orthographicHeight"]
    base = {"version": 2, "state": "ready", "fixture": fixture, "frame": frame, "camera": camera,
            "reference": reference, "initialRuleClock": 0, "ruleClock": 0, "pixelsPerMetre": ppm}
    fiducial = bytearray([20, 20, 20, 255] * 300 * 200)
    for channel, (name, point) in enumerate(reference.items()):
        px, py = oracle.projected(point, base, [0, 0, 300, 200])
        x, y = round(px - .5), round(py - .5)
        if name == "ground": ground = [x + .5, y + .5]
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                index = ((y + dy) * 300 + x + dx) * 4
                fiducial[index:index + 4] = bytes([255 if i == channel else 0 for i in range(3)] + [255])
    page = bytearray(24 * 28 * 4)
    shape = {(x, y) for x in range(4, 20) for y in range(4, 10)}
    shape |= {(x, y) for x in range(4, 10) for y in range(10, 24)}
    for x, y in shape: page[(y * 24 + x) * 4:(y * 24 + x) * 4 + 4] = bytes([40, 150, 160, 255])
    page_file = folder / "page.png"
    write(page_file, 24, 28, page)
    page_info = {"file": page_file.name, "size": [24, 28], "sha256": oracle.sha(page_file)}
    frames = [frame]
    if fault == "stale":
        stale = {**copy.deepcopy(frame), "id": "idle.d2.s0", "clip": "idle", "sample": 0}
        stale["boxes"][0]["position"][0] += .15
        frames.append(stale)
    atlas_data = {"frames": frames, "pages": [page_info], "pixelsPerMetre": ppm,
                  "camera": {"pitchDegrees": 35, "yawDegrees": 45}}
    atlas = folder / "atlas.json"
    atlas.write_text(json.dumps(atlas_data))
    bound = frames[-1] if fault == "stale" else frame
    base.update(mesh_ready(bound, atlas_data, fault, reference["ground"]))
    base["reference"], base["fixture"], base["page"] = reference, fixture, page_info
    expected = oracle.expected_mask(frame, (24, 28, page), ground, 1, [0, 0, 300, 200])
    actual = expected
    if fault == "missing": actual = set()
    if fault == "flipped":
        actual = {(x, round(2 * ground[1] - 2 * frame["pivot"][1] + 27) - y) for x, y in expected}
    if fault == "stale": actual = {(x, y) for x, y in expected if x < ground[0] - 2}
    reference_depth = expected
    if cover == "front": reference_depth = {(x, y) for x, y in expected if y < ground[1] - 12}
    depth = actual & reference_depth
    if fault == "flat" or bad_depth: depth = {(x, y) for x, y in depth if y < ground[1] - 12}
    def raster(mask, colour):
        result = bytearray([20, 20, 20, 255] * 300 * 200)
        for x, y in mask: result[(y * 300 + x) * 4:(y * 300 + x) * 4 + 4] = bytes([*colour, 255])
        return result
    images = {"fiducials": fiducial, "alpha": raster(actual, [255] * 3),
              "referenceDepth": raster(reference_depth, [255] * 3), "depth": raster(depth, [255] * 3),
              "context": raster(actual, [255] * 3 if white_context else [40, 150, 160])}
    captures = []
    for index, name in enumerate(oracle.PASSES):
        path = folder / (name + ".png")
        write(path, 300, 200, images[name])
        captures.append({"ready": {**copy.deepcopy(base), "epoch": fixture["ordinal"] * 5 + index,
                                    "pass": name}, "png": str(path), "sha256": oracle.sha(path)})
    return atlas, captures


def python_decode(helper, image, prefix, crop=None):
    width, height, pixels = read(image)
    if crop is None: return [width, height]
    x, y, w, h = crop
    data = bytearray()
    for row in range(y, y + h): data.extend(pixels[(row * width + x) * 4:(row * width + x + w) * 4])
    return crop, bytes(data)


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

    def test_ready_epoch_pass_and_fixture_must_be_fresh(self):
        ready = {"version": 2, "state": "ready", "epoch": 6, "pass": "alpha",
                 "fixture": {"ordinal": 1}, "ruleClock": 0, "initialRuleClock": 0}
        host.validate_ready(ready, 6)
        for key, value in [("epoch", 5), ("pass", "context"), ("ruleClock", 1), ("version", 1)]:
            with self.assertRaises(ValueError):
                host.validate_ready({**ready, key: value}, 6)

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
        for level in [-1, 0, 1]:
            for clip in oracle.CLIPS:
                for direction in range(8):
                    results.append({"fixture": {"clip": clip, "direction": direction, "level": level,
                        "fault": "none", "negativeExpected": False,
                        "frameID": f"{clip}.d{direction}.s{0 if clip in ('idle', 'guard') else 6}",
                        "cover": "none", "ordinal": len(results)}})
        for fault in ["missing", "flipped", "stale"]:
            results.append({"fixture": {"clip": "slash", "direction": 2, "level": 0,
                "fault": fault, "negativeExpected": True, "frameID": "slash.d2.s6",
                "cover": "none", "ordinal": len(results)}})
        results.append({"fixture": {"clip": "run", "direction": 3, "level": 0, "fault": "flat",
            "negativeExpected": True, "frameID": "run.d3.s6", "cover": "none", "ordinal": len(results)}})
        for cover in ["front", "behind"]:
            results.append({"fixture": {"clip": "run", "direction": 3, "level": 0, "fault": "none",
                "negativeExpected": False, "frameID": "run.d3.s6", "cover": cover, "ordinal": len(results)}})
        oracle.verify_coverage(results)
        with self.assertRaisesRegex(ValueError, "calibration_coverage"):
            oracle.verify_coverage([results[1], *results[1:]])
        bad = copy.deepcopy(results)
        bad[-1]["fixture"]["cover"] = "front"
        with self.assertRaisesRegex(ValueError, "cover_coverage"):
            oracle.verify_coverage(bad)
        bad = copy.deepcopy(results)
        bad[0]["fixture"]["ordinal"] = 1
        with self.assertRaisesRegex(ValueError, "fixture_order"):
            oracle.verify_coverage(bad)


class MeshTests(unittest.TestCase):
    def setUp(self):
        self.frame = {"id": "run.d3.s6", "direction": 3, "page": 0, "rect": [17, 21, 80, 120],
                      "pivot": [32, 100], "boxes": source_boxes()}
        self.atlas = {"frames": [self.frame], "pages": [{"size": [256, 256], "sha256": "a" * 64}],
                      "pixelsPerMetre": 64, "camera": {"yawDegrees": 45, "pitchDegrees": 35}}
        self.ready = mesh_ready(self.frame, self.atlas, ground=[-3, -3, -1.5])

    def test_actual_resource_projection_all_surfaces_and_world_elevation(self):
        result = oracle.verify_mesh(self.ready, self.atlas, self.frame)
        self.assertEqual((result["vertices"], result["triangles"]), (504, 252))
        self.assertTrue(result["sourceAndMaterialProjectionVerified"])
        self.assertNotIn("uvCorners", self.ready["sprite"])

    def test_actual_geometry_identity_and_report_hash_are_checked(self):
        for field, value, reason in [("meshFrame", "idle.d3.s0", "actual_mesh_identity"),
                                      ("meshTriangleCount", 251, "actual_mesh_triangle_count"),
                                      ("meshSHA256", "0" * 64, "actual_mesh_hash")]:
            changed = copy.deepcopy(self.ready)
            changed["sprite"][field] = value
            with self.assertRaisesRegex(ValueError, reason):
                oracle.verify_mesh(changed, self.atlas, self.frame)

    def test_changed_mesh_buffers_cannot_be_hidden_behind_a_matching_new_digest(self):
        mutations = [("positions", 0, 0, .1, "actual_mesh_source_positions"),
                     ("rawUVs", 0, 1, .1, "actual_mesh_uv"),
                     ("mappedUVs", 0, 0, .1, "actual_mesh_material_uv"),
                     ("worldPositions", 0, 1, .1, "actual_mesh_world_positions")]
        for field, vertex, axis, delta, reason in mutations:
            changed = copy.deepcopy(self.ready)
            changed["mesh"][field][vertex][axis] += delta
            digest = oracle.geometry_hash(changed["mesh"])
            changed["mesh"]["sha256"] = changed["sprite"]["meshSHA256"] = digest
            with self.assertRaisesRegex(ValueError, reason):
                oracle.verify_mesh(changed, self.atlas, self.frame)
        changed = copy.deepcopy(self.ready)
        changed["mesh"]["indices"][:2] = reversed(changed["mesh"]["indices"][:2])
        digest = oracle.geometry_hash(changed["mesh"])
        changed["mesh"]["sha256"] = changed["sprite"]["meshSHA256"] = digest
        with self.assertRaisesRegex(ValueError, "actual_mesh_source_indices"):
            oracle.verify_mesh(changed, self.atlas, self.frame)

    def test_floor_bias_is_rejected_even_when_local_buffers_and_hash_are_correct(self):
        changed = copy.deepcopy(self.ready)
        for point in changed["mesh"]["worldPositions"]: point[1] += .02
        with self.assertRaisesRegex(ValueError, "actual_mesh_world_positions"):
            oracle.verify_mesh(changed, self.atlas, self.frame)

    def test_reflection_reads_every_actual_resource_uv(self):
        reflected = mesh_ready(self.frame, self.atlas, fault="flipped")
        oracle.verify_mesh(reflected, self.atlas, self.frame)
        reflected["fixture"]["fault"] = "none"
        with self.assertRaisesRegex(ValueError, "actual_mesh_uv"):
            oracle.verify_mesh(reflected, self.atlas, self.frame)

    def test_flat_control_has_actual_quad_buffers_not_depth_mesh_claims(self):
        flat = mesh_ready(self.frame, self.atlas, fault="flat")
        result = oracle.verify_mesh(flat, self.atlas, self.frame)
        self.assertEqual((result["vertices"], result["triangles"]), (4, 2))
        flat["sprite"]["geometryMode"] = "depth-mesh"
        with self.assertRaisesRegex(ValueError, "actual_mesh_identity"):
            oracle.verify_mesh(flat, self.atlas, self.frame)


class ProtocolTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="lauder-sprite-protocol-")
        self.folder = Path(self.temporary.name)
        self.decode = patch.object(oracle, "decode", python_decode)
        self.decode.start()

    def tearDown(self):
        self.decode.stop()
        self.temporary.cleanup()

    def verify(self, **kwargs):
        atlas, captures = synthetic_capture(self.folder / "fixture", **kwargs)
        return oracle.verify_fixture(atlas, captures, None, self.folder / "verification")

    def test_all_four_negative_controls_have_their_intended_raster_failures(self):
        for fault in ["none", "missing", "flipped", "stale", "flat"]:
            with self.subTest(fault=fault):
                atlas, captures = synthetic_capture(self.folder / fault, fault=fault)
                result = oracle.verify_fixture(atlas, captures, None, self.folder / (fault + "-verified"))
                self.assertTrue(result["passed"])
                self.assertEqual(result["raster"]["accepted"], fault in ("none", "flat"))
                self.assertEqual(result["depth"]["accepted"], fault == "none")
                if fault == "none": self.assertGreaterEqual(result["contextColourReturn"]["matches"], 4)

    def test_source_correct_alpha_does_not_hide_floor_clipping(self):
        with self.assertRaisesRegex(ValueError, "depth_alpha_registration"):
            self.verify(bad_depth=True)

    def test_flat_negative_cannot_pass_when_depth_raster_matches_source(self):
        atlas, captures = synthetic_capture(self.folder / "fixture", fault="flat")
        captures[3]["png"], captures[3]["sha256"] = captures[2]["png"], captures[2]["sha256"]
        with self.assertRaisesRegex(ValueError, "flat_depth_control_false_pass"):
            oracle.verify_fixture(atlas, captures, None, self.folder / "verification")

    def test_front_and_behind_cover_are_depth_tested(self):
        for cover in ["front", "behind"]:
            atlas, captures = synthetic_capture(self.folder / cover, cover=cover)
            result = oracle.verify_fixture(atlas, captures, None, self.folder / (cover + "-verified"))
            self.assertEqual(result["cover"]["placement"], cover)
            self.assertGreater(result["cover"]["remainingPixels"], 0)
            self.assertEqual(result["cover"]["removedBeyondTolerance"] >= 3, cover == "front")

    def test_front_cover_negative_cannot_claim_occlusion_when_body_is_intact(self):
        atlas, captures = synthetic_capture(self.folder / "fixture", cover="front")
        for index in (2, 3):
            captures[index]["png"], captures[index]["sha256"] = captures[1]["png"], captures[1]["sha256"]
        with self.assertRaisesRegex(ValueError, "front_cover_did_not_occlude"):
            oracle.verify_fixture(atlas, captures, None, self.folder / "verification")

    def test_five_pass_order_epoch_clock_and_canonical_box_bindings_are_checked(self):
        mutations = [(lambda c: c.reverse(), "capture_passes"),
                     (lambda c: c[2]["ready"].update(epoch=99), "capture_epoch"),
                     (lambda c: c[2]["ready"].update(ruleClock=1), "rule_clock_advanced"),
                     (lambda c: c[2]["ready"]["frame"].update(crop=[0, 0, 24, 28]), "canonical_frame_binding"),
                     (lambda c: c[2]["ready"]["frame"]["boxes"][0]["size"].__setitem__(0, .5),
                      "canonical_frame_binding")]
        for index, (mutate, reason) in enumerate(mutations):
            atlas, captures = synthetic_capture(self.folder / str(index))
            mutate(captures)
            with self.assertRaisesRegex(ValueError, reason):
                oracle.verify_fixture(atlas, captures, None, self.folder / (str(index) + "-verified"))

    def test_first_fixture_colour_return_rejects_a_stale_white_material(self):
        with self.assertRaisesRegex(ValueError, "context_colour_return"):
            self.verify(white_context=True)
        colour = json.loads((self.folder / "verification/context-colour.json").read_text())
        self.assertEqual(colour["matches"], 0)
        self.assertGreaterEqual(colour["whitePixels"], 4)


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

    def test_native_decode_checks_five_pass_depth_and_all_four_negative_controls(self):
        for fault in ["none", "missing", "flipped", "stale", "flat"]:
            atlas, captures = synthetic_capture(self.folder / ("complete-" + fault), fault=fault)
            result = oracle.verify_fixture(atlas, captures, self.binary,
                                           self.folder / ("complete-" + fault + "-verified"))
            self.assertTrue(result["passed"])
            self.assertEqual(result["raster"]["accepted"], fault in ("none", "flat"))
            self.assertEqual(result["depth"]["accepted"], fault == "none")
        atlas, captures = synthetic_capture(self.folder / "complete-white", white_context=True)
        with self.assertRaisesRegex(ValueError, "context_colour_return"):
            oracle.verify_fixture(atlas, captures, self.binary, self.folder / "complete-white-verified")


if __name__ == "__main__":
    unittest.main()
