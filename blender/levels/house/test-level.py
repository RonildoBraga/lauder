#!/usr/bin/env python3
"""Portable level/schema/provenance mutations; never changes authored source data."""
import copy
import json
import math
from pathlib import Path
import shutil
import tempfile
import unittest
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from level import ROOT, SOURCE, OUTPUT, TOOLS, validate, verify


class LevelTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        verify()
        cls.baseline = json.loads((ROOT / OUTPUT).read_text())

    def test_current_saved_source_and_checked_output_match(self):
        proof = verify()
        self.assertEqual(proof["levels"], 3)
        self.assertEqual(proof["stairs"], 2)
        self.assertEqual(proof["visualNodes"], 182)

    def test_missing_malformed_or_duplicated_lighting_is_refused(self):
        mutations = [lambda d: d.pop("lighting"), lambda d: d.update(version=1),
                     lambda d: d["lighting"].update(version=2),
                     lambda d: d["lighting"].update(id="daytime"),
                     lambda d: d["lighting"].update(exposure=float("nan")),
                     lambda d: d["lighting"]["key"].update(direction=[0,0,0]),
                     lambda d: d["lighting"]["key"].update(energy=0),
                     lambda d: d["lighting"]["fill"].update(colour=[1,1,2]),
                     lambda d: d["lighting"].update(ambient={})]
        for mutate in mutations:
            data = copy.deepcopy(self.baseline)
            mutate(data)
            with self.subTest(mutation=mutate), self.assertRaises(ValueError): validate(data)

    def test_visual_duplicate_ids_and_parent_cycles_are_refused(self):
        for mode in ("duplicate", "cycle", "missing-parent"):
            data = copy.deepcopy(self.baseline)
            nodes = data["presentation"]["environment"]["nodes"]
            if mode == "duplicate": nodes[1]["id"] = nodes[0]["id"]
            elif mode == "cycle": nodes[0]["parent"] = nodes[0]["id"]
            else: nodes[0]["parent"] = "not-authored"
            with self.subTest(mode=mode), self.assertRaises(ValueError): validate(data)

    def test_invalid_stair_room_and_visibility_links_are_refused(self):
        mutations = [lambda d: d["layout"]["stairs"][0]["end"].__setitem__(0,99),
                     lambda d: d["layout"]["stairs"][0].update(to=40),
                     lambda d: d["layout"]["doorways"][0]["spaces"].__setitem__(0,"missing-room"),
                     lambda d: d["presentation"]["environment"]["tracked"].append("missing-owner"),
                     lambda d: d["presentation"]["stage"]["bindings"].update(exitReady="missing-node")]
        for mutate in mutations:
            data = copy.deepcopy(self.baseline)
            mutate(data)
            with self.assertRaises(ValueError): validate(data)

    def test_a_floor_slab_cannot_cover_its_stair_opening(self):
        data = copy.deepcopy(self.baseline)
        upper = next(level for level in data["layout"]["levels"] if level["id"] == 1)
        upper["floors"].append([-0.1,-4,1.7,-0.5])
        with self.assertRaisesRegex(ValueError,"Stair opening"):
            validate(data)

    def test_nearly_aligned_stair_endpoints_are_refused(self):
        data = copy.deepcopy(self.baseline)
        stair = data["layout"]["stairs"][0]
        stair["start"][0], stair["end"][0] = 0.8, 0.800005
        with self.assertRaisesRegex(ValueError, "Z-aligned"):
            validate(data)

    def test_tracked_boxes_have_exactly_one_ancestor_section_owner(self):
        for mode in ("missing-wall-top", "duplicate-owner", "overlapping-stair-owners", "tracked-group"):
            data = copy.deepcopy(self.baseline)
            env = data["presentation"]["environment"]
            pieces = env["section"]["pieces"]
            if mode == "missing-wall-top":
                pieces[:] = [p for p in pieces if p["node"] != "environment.wall-top.ground.6"]
            elif mode == "duplicate-owner":
                pieces.append(copy.deepcopy(pieces[0]))
            else:
                group = env["stairs"][0]["node"]
                if mode == "tracked-group":
                    env["tracked"].append(group)
                else:
                    child = next(n["id"] for n in env["nodes"]
                                 if n["parent"] == group and n["id"] in env["tracked"])
                    owner = copy.deepcopy(next(p for p in pieces if p["node"] == group))
                    owner["node"] = child
                    pieces.append(owner)
            with self.subTest(mode=mode), self.assertRaisesRegex(ValueError, "section owner|must be a box"):
                validate(data)

    def test_clipping_owners_reject_local_and_parent_world_rotation(self):
        rotation = [0,math.sqrt(0.5),0,math.sqrt(0.5)]
        for domain, mode in (("environment","local"),("environment","parent"),("stage","local")):
            data = copy.deepcopy(self.baseline)
            presentation = data["presentation"][domain]
            identity = (next(p["node"] for p in presentation["section"]["pieces"] if p["role"] == "opening")
                        if domain == "environment" else presentation["bindings"]["shortcutDoor"])
            index = {node["id"]:node for node in presentation["nodes"]}
            target = index[identity]
            if mode == "parent":
                if target["parent"] is None:
                    presentation["nodes"].append({"id":"test.rotated-parent","name":"test.rotated-parent",
                                                  "parent":None,"order":max(n["order"] for n in presentation["nodes"])+1,
                                                  "position":[0,0,0],"rotation":[0,0,0,1],"enabled":True,"box":None,"spriteID":None})
                    target["parent"] = "test.rotated-parent"
                    target = presentation["nodes"][-1]
                else:
                    target = index[target["parent"]]
            target["rotation"] = rotation
            with self.subTest(domain=domain,mode=mode), self.assertRaisesRegex(ValueError,"globally unrotated"):
                validate(data)

    def test_nonfinite_empty_geometry_and_bad_materials_are_refused(self):
        mutations = [lambda d: d["layout"]["anchors"]["heroSpawn"].__setitem__(0,float("nan")),
                     lambda d: d["layout"]["levels"][0]["floors"][0].__setitem__(2,-100),
                     lambda d: d["presentation"]["environment"]["nodes"][1]["box"]["size"].__setitem__(0,-1),
                     lambda d: d["presentation"]["environment"]["nodes"][1]["box"]["colour"].__setitem__(0,1.5)]
        for mutate in mutations:
            data = copy.deepcopy(self.baseline)
            mutate(data)
            with self.assertRaises(ValueError): validate(data)

    def test_changed_source_export_and_tool_cannot_reuse_old_receipt(self):
        for mutation in (SOURCE, OUTPUT, TOOLS[1]):
            with tempfile.TemporaryDirectory(prefix="lauder-world-proof-") as folder:
                root = Path(folder)
                for name in [SOURCE, OUTPUT, *TOOLS, "blender/levels/house/manifest.json"]:
                    target = root / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(ROOT/name,target)
                self.assertEqual(verify(root)["visualNodes"],182)
                with (root/mutation).open("ab") as stream: stream.write(b"changed")
                with self.assertRaises(ValueError): verify(root)


if __name__ == "__main__":
    unittest.main()
