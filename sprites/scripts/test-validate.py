#!/usr/bin/env python3
"""Offline image/metadata mutations; no Blender, GPU, Swift compiler or dependency install."""
import copy
import hashlib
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
import export as packing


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


class PackingTests(unittest.TestCase):
    def test_identical_pixels_share_payload_without_merging_frame_metadata(self):
        frames=[{"id":name,"pose":name} for name in ("a","b","c")]
        images={"a":(1,1,b"abcd"),"b":(1,1,b"abcd"),"c":(1,1,b"abce")}
        unique,aliases=packing.identical_pixels(frames,images)
        self.assertEqual([f['id'] for f in unique],["a","c"])
        self.assertEqual(aliases,{"a":"a","b":"a","c":"c"})
        self.assertEqual(frames[1],{"id":"b","pose":"b"})

    def test_lossless_crop_preserves_rgba_and_world_pivot(self):
        width, height = 12, 12
        pixels = bytearray(width * height * 4)
        for y in range(3, 9):
            for x in range(4, 8):
                at = (y * width + x) * 4
                pixels[at:at + 4] = bytes([x * 20, y * 15, 90, (x + y) * 13])
        bounds = png.alpha_bounds(width, height, pixels)
        crop = packing.crop_bounds(bounds, [width, height], 2)
        self.assertEqual(crop, [2, 1, 8, 10])
        result = packing.crop_pixels(pixels, width, crop)
        self.assertEqual(len(result), crop[2] * crop[3] * 4)
        self.assertEqual(png.alpha_bounds(crop[2], crop[3], result), [2, 2, 6, 8])
        pivot = [1.25, 10.5]  # The rebased foot pivot may legitimately leave the crop.
        rebased = [pivot[0] - crop[0], pivot[1] - crop[1]]
        self.assertLess(rebased[0], 0)
        ppm = 84.5
        for y in range(3, 9):
            for x in range(4, 8):
                original = (y * width + x) * 4
                local = ((y - crop[1]) * crop[2] + x - crop[0]) * 4
                self.assertEqual(result[local:local + 4], pixels[original:original + 4])
                self.assertAlmostEqual((x - pivot[0]) / ppm, (x - crop[0] - rebased[0]) / ppm)
                self.assertAlmostEqual((pivot[1] - y) / ppm, (rebased[1] - y + crop[1]) / ppm)

    def test_crop_clamps_to_source_canvas_without_resampling(self):
        self.assertEqual(packing.crop_bounds([0, 0, 3, 4], [5, 5], 2), [0, 0, 5, 5])
        self.assertEqual(packing.crop_bounds([4, 4, 5, 5], [5, 5], 2), [2, 2, 3, 3])

    def test_packing_is_deterministic_bounded_and_does_not_resize(self):
        frames = [{"id": f"walk.d0.s{i}", "clip": "walk", "direction": 0, "sample": i}
                  for i in range(5)]
        sizes = {f["id"]: size for f, size in zip(frames, ([7, 7], [11, 6], [8, 8], [9, 7], [13, 5]))}
        pages, placed = packing.layout(frames, sizes, 16)
        self.assertEqual((pages, placed), packing.layout(list(reversed(frames)), sizes, 16))
        self.assertGreater(len(pages), 1)
        for frame in frames:
            page, rect = placed[frame["id"]]
            self.assertEqual(rect[2:], sizes[frame["id"]])
            self.assertLessEqual(rect[0] + rect[2], pages[page][0])
            self.assertLessEqual(rect[1] + rect[3], pages[page][1])
            self.assertTrue(all(0 < n <= 16 and n % 4 == 0 for n in pages[page]))
        for index, a in enumerate(frames):
            page_a, (x, y, w, h) = placed[a["id"]]
            for b in frames[index + 1:]:
                page_b, (u, v, s, t) = placed[b["id"]]
                self.assertTrue(page_a != page_b or x + w <= u or u + s <= x or y + h <= v or v + t <= y)
        sizes[frames[0]["id"]] = [17, 7]
        with self.assertRaises(ValueError): packing.layout(frames, sizes, 16)

    def test_offline_comparison_can_exceed_runtime_page_limit_without_dropping_frames(self):
        frames=[{"id":f"comparison.{i:02}","clip":"run","direction":0,"sample":i} for i in range(16)]
        sizes={frame["id"]:[16,16] for frame in frames}
        with self.assertRaisesRegex(ValueError,"more than 8"):
            packing.layout(frames,sizes,16)
        pages,placed=packing.layout(frames,sizes,16,max_pages=None)
        self.assertEqual(pages,[[16,16]]*16)
        self.assertEqual(set(placed),set(sizes))
        self.assertEqual({page for page,rect in placed.values()},set(range(16)))
        self.assertTrue(all(rect==[0,0,16,16] for page,rect in placed.values()))

    def test_runtime128_eight_heading_crop_fixture_retains_exact_layout(self):
        # Existing128-tier run sample3 crops; pin the established default packing, not a rescaled fixture.
        frames=[{"id":f"run.d{i}.s3","clip":"run","direction":i,"sample":3} for i in range(8)]
        sizes={f["id"]:size for f,size in zip(frames,([90,127],[129,122],[183,115],[164,147],
                                                     [90,175],[129,154],[183,124],[164,125]))}
        pages,placed=packing.layout(frames,sizes,2048)
        self.assertEqual(pages,[[1132,176]])
        expected=[[383,0,90,127],[820,0,129,122],[949,0,183,115],[219,0,164,147],
                  [0,0,90,175],[90,0,129,154],[637,0,183,124],[473,0,164,125]]
        self.assertEqual(placed,{f["id"]:(0,rect) for f,rect in zip(frames,expected)})

    def test_first_fit_reuses_an_earlier_shelf_instead_of_allocating_another_page(self):
        frames = [{"id": f"walk.d0.s{i}", "clip": "walk", "direction": 0, "sample": i}
                  for i in range(4)]
        sizes = {frame["id"]: size for frame, size in zip(frames, ([10, 10], [10, 6], [6, 5], [6, 5]))}
        pages, placed = packing.layout(frames, sizes, 16)
        self.assertEqual(pages, [[16, 16]])
        self.assertEqual(placed[frames[2]["id"]], (0, [10, 0, 6, 5]))
        self.assertEqual(placed[frames[3]["id"]], (0, [10, 10, 6, 5]))

    def test_one_transparent_texel_per_frame_separates_neighboring_opaque_pixels(self):
        pixels = bytearray(8 * 8 * 4)
        for y in range(2, 6):
            for x in range(2, 6):
                at = (y * 8 + x) * 4
                pixels[at:at + 4] = bytes([240, 80, 20, 255])
        crop = packing.crop_bounds(png.alpha_bounds(8, 8, pixels), [8, 8], 1)
        self.assertEqual(crop, [1, 1, 6, 6])
        raw = packing.crop_pixels(pixels, 8, crop)
        bled = png.bleed(6, 6, raw, 2)
        self.assertEqual(bled[3::4], raw[3::4])
        self.assertEqual(png.alpha_bounds(6, 6, bled), [1, 1, 5, 5])
        for y in range(6):
            for x in range(6):
                if x in (0, 5) or y in (0, 5):
                    self.assertEqual(bled[(y * 6 + x) * 4 + 3], 0)

    def test_depth_geometry_retains_quaternion_rotation_and_all_assembly_parts(self):
        self.assertEqual(validate.rotate([0, 0, 0, 1], [1, 2, 3]), [1, 2, 3])
        q = 2 ** -0.5
        rotated = validate.rotate([0, 0, q, q], [1, 0, 0])
        for actual, expected in zip(rotated, [0, 1, 0]): self.assertAlmostEqual(actual, expected)
        recipe = json.loads((validate.ROOT / "sprites/mannequin.json").read_text())
        poses = json.loads((validate.ROOT / recipe["pose"]).read_text())
        expected = validate.expected_boxes(recipe, poses)
        self.assertEqual(len(expected), 21)
        boxes = [{"name": name, "position": [0, 1, 0], "rotation": [0, 0, 0, 1],
                  "size": size, "colour": colour} for name, (size, colour) in expected.items()]
        self.assertEqual(set(validate.validate_boxes({"boxes": boxes}, expected)), set(expected))
        boxes[0]["rotation"] = [0, 0, 0, 2]
        with self.assertRaisesRegex(ValueError, "unit length"):
            validate.validate_boxes({"boxes": boxes}, expected)


class ActorProfileTests(unittest.TestCase):
    def recipe(self, actor):
        return json.loads((validate.ROOT / validate.family(actor)["recipe"]).read_text())

    def test_capture_profiles_preserve_scale_and_have_distinct_complete_frames(self):
        hero, sentry = self.recipe("hero"), self.recipe("sentry")
        for actor, recipe, count in (("hero", hero, 416), ("sentry", sentry, 736)):
            validate.validate_recipe(recipe, actor)
            self.assertEqual(sum(samples for _, samples in validate.family(actor)["clips"].values()) * 8, count)
        self.assertEqual(hero["camera"], sentry["camera"])
        self.assertEqual(hero["render"], sentry["render"])
        self.assertEqual(hero["runtimeTier"], sentry["runtimeTier"])
        self.assertEqual(hero["maximumRuntimeRGBABytes"], 32 * 1024 * 1024)
        self.assertEqual(sentry["maximumRuntimeRGBABytes"], 64 * 1024 * 1024)
        self.assertNotEqual(validate.family("hero")["prefix"], validate.family("sentry")["prefix"])

    def test_sentry_assembly_has_no_shield_and_its_actual_larger_sword(self):
        recipe = self.recipe("sentry")
        poses = json.loads((validate.ROOT / recipe["pose"]).read_text())
        boxes = validate.expected_boxes(recipe, poses)
        self.assertEqual(len(boxes), 20)
        self.assertNotIn("shield", boxes)
        self.assertEqual(boxes["blade"][0], [0.12, 0.075, 1.7])
        self.assertIn("sprites/sentry.json", validate.inputs(recipe))
        self.assertNotIn("sprites/mannequin.json", validate.inputs(recipe))

    def test_capture_contract_rejects_missing_states_shield_colour_or_budget_changes(self):
        baseline = self.recipe("sentry")
        mutations = [lambda r: r["clips"].pop(),
                     lambda r: r.update(hasShield=True),
                     lambda r: r.update(hasShield=0),
                     lambda r: r["palette"]["accent"].__setitem__(0, 0.22),
                     lambda r: r["equipment"]["bladeSize"].__setitem__(2, 1.45),
                     lambda r: r.update(maximumRuntimeRGBABytes=80 * 1024 * 1024),
                     lambda r: r["clips"][1].update(samples=6)]
        for mutate in mutations:
            recipe = copy.deepcopy(baseline)
            mutate(recipe)
            with self.assertRaises(ValueError): validate.validate_recipe(recipe, "sentry")

    def test_all_actor_validation_never_skips_an_unpublished_family(self):
        with patch.object(validate, "validate", side_effect=[{"frames": 416}, FileNotFoundError("missing sentry")]) as check:
            with self.assertRaises(FileNotFoundError): validate.validate_all()
            self.assertEqual([call.kwargs["actor"] for call in check.call_args_list], ["hero", "sentry"])

    def test_scene_validation_counts_both_actors_and_the_house_replacement(self):
        with tempfile.TemporaryDirectory(prefix="lauder-scene-budget-") as name:
            root = Path(name)
            script = root / "sprites/scripts/house-validate.py"
            script.parent.mkdir(parents=True)
            script.write_text("def validate(root): return {'rgba8BaseBytes': 32 * 1024 * 1024}\n")
            with patch.object(validate, "validate_all", return_value={
                "hero": {"rgba8BaseBytes": 32 * 1024 * 1024},
                "sentry": {"rgba8BaseBytes": 48 * 1024 * 1024},
            }):
                self.assertEqual(validate.validate_scene(root)["rgba8BaseBytes"], 112 * 1024 * 1024)
                script.write_text("def validate(root): return {'rgba8BaseBytes': 32 * 1024 * 1024 + 1}\n")
                with self.assertRaisesRegex(ValueError, "Aggregate scene"):
                    validate.validate_scene(root)
                script.unlink()
                with self.assertRaisesRegex(ValueError, "Missing mandatory house"):
                    validate.validate_scene(root)


class PilotMutations(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = validate.ROOT / validate.OUTPUT
        cls.baseline = json.loads((cls.source / "mannequin-atlas.json").read_text())
        # Mutations must start from a valid fresh capture; an obsolete baseline must not
        # make unrelated broken cases appear to pass before reaching their real guard.
        validate.validate()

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

    def refuses(self, message=None):
        self.save()
        if message:
            with self.assertRaisesRegex(ValueError, message): validate.validate(output=self.output)
        else:
            with self.assertRaises((ValueError, OSError)): validate.validate(output=self.output)

    def first(self, clip):
        return next(frame for frame in self.data["frames"] if frame["clip"] == clip)

    def test_committed_capture_passes_without_blender(self):
        result = validate.validate(output=self.output)
        self.assertEqual(result["frames"], 416)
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
        self.assertEqual(result["frames"], 416)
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

    def test_actual_exposure_must_match_exact_blender_float32(self):
        bits = struct.unpack(">I", struct.pack(">f", self.data["capture"]["actualSettings"]["exposure"]))[0]
        self.data["capture"]["actualSettings"]["exposure"] = struct.unpack(">f", struct.pack(">I", bits + 1))[0]
        self.refuses("Actual render setting mismatch: exposure")

    def test_actual_capture_lamp_colour_energy_and_direction_must_match(self):
        for name in ("key", "fill"):
            for field, value in (("colour", [.1,.2,.3]), ("energy", 9), ("direction", [0,-1,0])):
                self.data = copy.deepcopy(self.baseline)
                self.data["capture"]["actualSettings"][name][field] = value
                with self.subTest(name=name, field=field): self.refuses("differs from world profile")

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
                for point in frame["projectedLandmarks"].values(): point[0] += 1
        self.refuses("Fixed source canvas/pivot")

    def test_crop_bounds_dimensions_and_rebased_pivot_are_verified(self):
        for mutate in (
            lambda f: f["crop"].__setitem__(0, -1),
            lambda f: f["crop"].__setitem__(2, f["crop"][2] + 1),
            lambda f: f["pivot"].__setitem__(0, f["pivot"][0] + 1),
        ):
            self.data = copy.deepcopy(self.baseline)
            mutate(self.data["frames"][0])
            self.refuses()

    def test_decoded_alpha_cannot_touch_the_internal_packing_gutter(self):
        frame = self.data["frames"][0]
        page = self.data["pages"][frame["page"]]
        path = self.output / page["file"]
        width, height, pixels = png.read(path)
        x, y, _, _ = frame["rect"]
        offset = (y * width + x) * 4
        pixels[offset:offset + 4] = bytes([220, 40, 20, 255])
        png.write(path, width, height, pixels)
        page["sha256"] = validate.sha(path)
        frame["alphaBounds"] = png.alpha_bounds(width, height, pixels, frame["rect"])
        frame["pixelsSHA256"] = hashlib.sha256(packing.crop_pixels(pixels,width,frame["rect"])).hexdigest()
        self.refuses("Visible pixels touch canvas/gutter")

    def test_depth_boxes_must_keep_complete_unique_named_assembly(self):
        for mode in ("missing", "duplicate", "unknown"):
            self.data = copy.deepcopy(self.baseline)
            boxes = self.data["frames"][0]["boxes"]
            if mode == "missing": boxes.pop()
            elif mode == "duplicate": boxes[1] = copy.deepcopy(boxes[0])
            else: boxes[0]["name"] = "unreviewed-part"
            self.refuses("Missing, duplicate or unexpected depth box")

    def test_depth_box_scale_colour_and_unit_rotation_cannot_drift(self):
        mutations = [("size", 0, -1, "positive"),
                     ("size", 0, 1, "dimensions changed"),
                     ("rotation", 3, 5, "unit length"),
                     ("colour", 0, 0.99, "colour changed"),
                     ("position", 1, float("nan"), "Non-finite")]
        for key, index, value, reason in mutations:
            with self.subTest(key=key, value=value):
                self.data = copy.deepcopy(self.baseline)
                self.data["frames"][0]["boxes"][0][key][index] = value
                self.refuses(reason)

    def test_depth_geometry_must_match_its_registration_landmark(self):
        foot = next(b for b in self.data["frames"][0]["boxes"] if b["name"] == "foot.L")
        foot["position"][2] += 0.25
        self.refuses("Depth-box bone/contact landmark mismatch")

    def test_guard_uses_the_actual_braced_shield_position(self):
        frame = self.first("guard")
        shield = next(b for b in frame["boxes"] if b["name"] == "shield")
        shield["position"][0] += 0.1
        frame["landmarks"]["shieldGrip"][0] += 0.1
        recipe = json.loads((validate.ROOT / "sprites/mannequin.json").read_text())
        x, y = validate.project(frame["landmarks"]["shieldGrip"], recipe["camera"])
        frame["projectedLandmarks"]["shieldGrip"] = [frame["pivot"][0] + x * self.data["pixelsPerMetre"],
                                                      frame["pivot"][1] - y * self.data["pixelsPerMetre"]]
        self.refuses("Guard shield is not in its braced position")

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
        for clip in ("slash", "dodge"):
            self.data = copy.deepcopy(self.baseline)
            self.data["clips"][clip]["phases"]["active"][0]["sample"] = 5
            self.refuses("Phase endpoints/aliases")
            self.data = copy.deepcopy(self.baseline)
            self.first(clip)["poseTime"] += 0.01
            self.refuses("Frame authored phase time mismatch")

    def test_run_cycle_and_root_motion_cannot_drift(self):
        for clip in ("walk", "run"):
            self.data = copy.deepcopy(self.baseline)
            self.first(clip)["cycle"] += 0.1
            self.refuses("Invalid loop sample")
        self.data = copy.deepcopy(self.baseline)
        self.data["maximumNormalisedRootXZ"] = 0.1
        self.refuses()

    def test_guard_still_and_action_cycle_metadata_are_not_interchangeable(self):
        self.first("guard")["poseTime"] = 0.1
        self.refuses("Still pose time mismatch")
        self.data = copy.deepcopy(self.baseline)
        self.first("dodge")["cycle"] = 0.2
        self.refuses("Action frame carries a locomotion cycle")

    def test_dynamic_pages_do_not_bypass_the_total_rgba_budget(self):
        recipe = json.loads((validate.ROOT / "sprites/mannequin.json").read_text())
        total = self.data["rgba8BaseBytes"]
        source = self.data["pages"][0]
        while total <= recipe["maximumRuntimeRGBABytes"]:
            page = copy.deepcopy(source)
            page["file"] = f"mannequin-atlas-{len(self.data['pages'])}.png"
            shutil.copyfile(self.output / source["file"], self.output / page["file"])
            self.data["pages"].append(page)
            total += page["size"][0] * page["size"][1] * 4
        self.data["rgba8BaseBytes"] = self.data["possibleDecodedCPUBytes"] = total
        self.refuses("Runtime page allocation budget exceeded")

    def test_unbounded_pages_and_output_path_escape_are_rejected(self):
        self.data["pages"][0]["size"][0] = 4096
        self.refuses()
        self.data = copy.deepcopy(self.baseline)
        self.data["pages"][0]["file"] = "../outside.png"
        self.refuses()


class SentryMutations(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.profile = validate.family("sentry")
        cls.source = validate.ROOT / cls.profile["output"]
        cls.baseline = json.loads((cls.source / "sentry-atlas.json").read_text())
        validate.validate(actor="sentry")

    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lauder-sentry-mutation-")
        self.addCleanup(temporary.cleanup)
        self.output = Path(temporary.name)
        self.data = copy.deepcopy(self.baseline)
        for page in self.data["pages"]:
            shutil.copyfile(self.source / page["file"], self.output / page["file"])

    def refuses(self, reason):
        (self.output / "sentry-atlas.json").write_text(json.dumps(self.data))
        with self.assertRaisesRegex(ValueError, reason):
            validate.validate(output=self.output, actor="sentry")

    def test_committed_sentry_capture_has_all_states_without_hero_recolour_or_shield(self):
        self.assertEqual(validate.validate(actor="sentry")["frames"], 736)
        self.assertTrue(all(len(f["boxes"]) == 20 for f in self.data["frames"]))

    def test_missing_thrust_pose_is_rejected(self):
        self.data["frames"].remove(next(f for f in self.data["frames"] if f["clip"] == "thrust"))
        self.data["capture"]["frameCount"] -= 1
        self.refuses("Duplicate/missing directional frames")

    def test_an_invented_shield_or_wrong_enemy_colour_is_rejected(self):
        self.data["frames"][0]["boxes"].append(copy.deepcopy(self.data["frames"][0]["boxes"][0]))
        self.refuses("Missing, duplicate or unexpected depth box")
        self.data = copy.deepcopy(self.baseline)
        self.data["assembly"]["palette"]["accent"] = [0.22, 0.58, 0.61]
        self.refuses("Capture assembly drift")

    def test_thrust_phase_and_reaction_time_cannot_be_relabelled(self):
        next(f for f in self.data["frames"] if f["clip"] == "thrust")["phaseProgress"] = 0.3
        self.refuses("Frame action phase/progress mismatch")
        self.data = copy.deepcopy(self.baseline)
        next(f for f in self.data["frames"] if f["clip"] == "hit")["poseTime"] = 0
        self.refuses("Reaction pose time mismatch")

    def test_sentry_pages_and_strict_pixel_tools_have_their_own_identity(self):
        self.data["pages"][0]["file"] = "mannequin-atlas-0.png"
        self.refuses("Unexpected canonical page name")
        self.data = copy.deepcopy(self.baseline)
        self.data["inputs"]["sprites/scripts/Sample.swift"] = "0" * 64
        self.refuses("Input/tool hash drift")


def load_tests(loader, tests, pattern):
    # The standard sprite suite covers every generated family without another CI entrypoint.
    import importlib.util
    path = Path(__file__).with_name("test-house.py")
    spec = importlib.util.spec_from_file_location("scene_house_tests", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return unittest.TestSuite((tests, loader.loadTestsFromModule(module)))


if __name__ == "__main__":
    unittest.main()
