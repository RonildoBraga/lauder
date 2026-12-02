#!/usr/bin/env python3
"""Portable source-link, neutral-image and allocation mutations for the lighting proof."""
import copy
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import candle_atlas as atlas
from png import write
from lighting import candle


class CandleDataTests(unittest.TestCase):
    def sample(self):
        return {"version": 1, "id": "candle-house-pilot", "room": {"id": "workshop", "level": 0,
                "bounds": {"minimum": [-6, 0, -7], "maximum": [2, 2.6, 2]}},
                "doorway": "house-entrance", "candles": [
                    {"id": "lighting.candle.0", "position": [-4, 1.2, -4], "colour": [1, .58, .25], "energy": 30, "radius": 4.5},
                    {"id": "lighting.candle.1", "position": [0, 1.2, 1], "colour": [1, .58, .25], "energy": 30, "radius": 4.5}]}

    def world(self):
        return {"layout": {"levels": [{"id": 0, "elevation": 0}],
                           "interiorVolumes": [{"level": 0, "bounds": [-18, -7, 2, 2]}],
                           "doorways": [{"name": "house-entrance", "spaces": ["outdoors", "workshop"],
                                         "centre": [2, .75], "alongX": False}]}}

    def test_source_room_and_portal_are_checked_against_current_world(self):
        self.assertEqual(candle.validate(self.sample(), self.world()), self.sample())
        for mutate in (lambda w: w["layout"]["doorways"][0].update(spaces=["outdoors", "service"]),
                       lambda w: w["layout"]["interiorVolumes"][0].update(bounds=[-6, -7, 1, 2]),
                       lambda w: w["layout"]["levels"][0].update(elevation=3)):
            world = self.world()
            mutate(world)
            with self.assertRaises(ValueError): candle.validate(self.sample(), world)

    def test_portal_plane_must_touch_an_actual_room_edge_on_either_axis(self):
        data = self.sample()
        data["room"]["bounds"]["maximum"][0] = 1
        with self.assertRaisesRegex(ValueError, "room edge"): candle.validate(data, self.world())
        world = self.world()
        world["layout"]["doorways"][0].update(centre=[0, 2], alongX=True)
        self.assertEqual(candle.validate(self.sample(), world), self.sample())
        world["layout"]["doorways"][0]["centre"][1] = 1
        with self.assertRaisesRegex(ValueError, "room edge"): candle.validate(self.sample(), world)

    def test_missing_extra_nonfinite_and_invalid_room_lights_are_rejected(self):
        mutations = [lambda d: d.update(version=True), lambda d: d.pop("room"),
                     lambda d: d.update(other=True), lambda d: d["room"].update(level=True),
                     lambda d: d["room"]["bounds"].update(maximum=[2, 0, 2]),
                     lambda d: d["candles"].pop(), lambda d: d["candles"][1].update(id="lighting.candle.0"),
                     lambda d: d["candles"][0].update(position=[-7, 1, -4]),
                     lambda d: d["candles"][0].update(energy=0), lambda d: d["candles"][0].update(energy=float("nan")),
                     lambda d: d["candles"][0].update(radius=21), lambda d: d["candles"][0].update(colour=[1, True, 0])]
        for mutate in mutations:
            data = self.sample()
            mutate(data)
            with self.subTest(mutation=mutate), self.assertRaises(ValueError): candle.validate(data)

    def test_receipt_binds_saved_source_export_and_all_producers(self):
        with tempfile.TemporaryDirectory(prefix="lauder-candle-source-") as folder:
            root = Path(folder)
            for name in [candle.SOURCE, *candle.TOOLS]:
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(name)
            world = root / "apple/sources/content/house-level.json"
            world.parent.mkdir(parents=True)
            world.write_text(json.dumps(self.world()))
            candle.publish(root, self.sample(), self.world())
            self.assertEqual(candle.verify(root), self.sample())
            for name in [candle.SOURCE, candle.OUTPUT, *candle.TOOLS]:
                path = root / name
                before = path.read_bytes()
                path.write_bytes(before + b" ")
                with self.subTest(file=name), self.assertRaises(ValueError): candle.verify(root)
                path.write_bytes(before)

    def test_publication_refuses_source_aliases_before_writing(self):
        for name in (candle.OUTPUT, candle.RECEIPT):
            for mode in ("symlink", "hardlink"):
                with self.subTest(name=name, mode=mode), tempfile.TemporaryDirectory(prefix="lauder-candle-alias-") as folder:
                    root = Path(folder)
                    source, output = root / candle.SOURCE, root / name
                    source.parent.mkdir(parents=True, exist_ok=True)
                    output.parent.mkdir(parents=True, exist_ok=True)
                    source.write_bytes(b"valuable authored source")
                    if mode == "symlink": output.symlink_to(source)
                    else: os.link(source, output)
                    with self.assertRaisesRegex(ValueError, "aliased"): candle.prepare_publish(root, self.sample(), self.world())
                    with self.assertRaisesRegex(ValueError, "aliased"): candle.publish(root, self.sample(), self.world())
                    self.assertEqual(source.read_bytes(), b"valuable authored source")
                    if name == candle.RECEIPT:
                        self.assertFalse((root / candle.OUTPUT).exists())


class CandleAtlasTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="lauder-candle-atlas-")
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        for source in (atlas.ROOT / atlas.OUTPUT).iterdir():
            shutil.copyfile(source, self.folder / source.name)
        self.path = self.folder / atlas.MANIFEST
        self.data = json.loads(self.path.read_text())

    def refuses(self, mutate):
        data = copy.deepcopy(self.data)
        mutate(data)
        self.path.write_text(json.dumps(data))
        with self.assertRaises((ValueError, KeyError)): atlas.validate(output=self.folder)

    def test_actual_neutral_capture_and_combined_allocation_pass(self):
        proof = atlas.validate(output=self.folder)
        self.assertEqual((proof["actors"], proof["frames"], proof["pages"]), (2, 16, 1))
        self.assertLessEqual(proof["rgba8BaseBytes"], 4 * 1024 * 1024)
        self.assertLessEqual(proof["sceneWithPilotRGBA8Bytes"], 112 * 1024 * 1024)

    def test_lit_images_cannot_be_relabelled_as_neutral(self):
        for mutate in (lambda d: d.update(mode="lit"),
                       lambda d: d["capture"]["hero"]["actualSettings"].update(captureMode="lit"),
                       lambda d: d["capture"]["sentry"]["actualSettings"].update(exposure=.63),
                       lambda d: d["capture"]["hero"]["actualSettings"].update(key={}),
                       lambda d: d["capture"]["sentry"]["actualSettings"].update(materialModels=["BSDF_PRINCIPLED"])):
            with self.subTest(mutation=mutate): self.refuses(mutate)

    def test_source_geometry_crop_heading_and_fingerprint_drift_are_rejected(self):
        for mutate in (lambda d: d["actors"]["hero"].pop(),
                       lambda d: d["actors"]["hero"][0]["boxes"][0]["position"].__setitem__(0, 99),
                       lambda d: d["actors"]["sentry"][0].update(direction=7),
                       lambda d: d["actors"]["hero"][0]["pivot"].__setitem__(0, 99),
                       lambda d: d["actors"]["sentry"][0]["crop"].__setitem__(0, -1),
                       lambda d: d["inputs"].__setitem__(next(iter(d["inputs"])), "0" * 64)):
            with self.subTest(mutation=mutate): self.refuses(mutate)

    def test_transparent_frame_and_aggregate_overflow_are_rejected(self):
        page = self.data["pages"][0]
        width, height = page["size"]
        write(self.folder / page["file"], width, height, bytearray(width * height * 4))
        self.refuses(lambda d: d["pages"][0].update(sha256=atlas.sha(self.folder / page["file"])))
        shutil.copyfile(atlas.ROOT / atlas.OUTPUT / page["file"], self.folder / page["file"])
        self.path.write_text(json.dumps(self.data))
        with patch.object(atlas, "allocation", return_value=atlas.SCENE_MAXIMUM):
            with self.assertRaisesRegex(ValueError, "allocation"): atlas.validate(output=self.folder)


if __name__ == "__main__":
    unittest.main()
