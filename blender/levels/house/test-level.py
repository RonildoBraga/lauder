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

    def test_structural_box_cannot_lose_sprite_identity_and_fall_back_to_native(self):
        data=json.loads((ROOT/OUTPUT).read_text())
        node=next(n for n in data['presentation']['environment']['nodes'] if n['id']=='environment.shell.upper.20')
        node['spriteID']=None
        with self.assertRaises(ValueError):validate(data)

    def test_current_saved_source_and_checked_output_match(self):
        proof = verify()
        self.assertEqual(proof["levels"], 1)
        self.assertEqual(proof["stairs"], 0)
        self.assertEqual(proof["visualNodes"], 122)

    def test_medicine_and_package_have_distinct_supported_floor_ownership(self):
        layout = self.baseline["layout"]
        self.assertEqual(layout["anchorLevels"]["healing"], 0)
        self.assertEqual(layout["anchorLevels"]["supplies"], 0)
        self.assertEqual(layout["anchors"]["healingPosition"], [-8, -5.5])
        self.assertEqual(layout["anchors"]["suppliesPosition"], [-15.5, 0])
        self.assertEqual(layout["areas"]["healingArea"], [-8.7, -6.2, -7.3, -4.8])
        for actual, expected in zip(layout["areas"]["suppliesArea"], [-16.2, -.7, -14.8, .7]):
            self.assertAlmostEqual(actual,expected,places=5)
        mutations = [lambda d: d["layout"]["anchors"].pop("suppliesPosition"),
                     lambda d: d["layout"]["areas"].pop("suppliesArea"),
                     lambda d: d["layout"]["anchorLevels"].pop("supplies"),
                     lambda d: d["layout"]["anchors"]["healingPosition"].__setitem__(0, 40),
                     lambda d: d["layout"]["areas"].update(healingArea=[0,-3,1,-1]),
                     lambda d: d["layout"]["anchorLevels"].update(supplies=99)]
        for mutation in mutations:
            changed = copy.deepcopy(self.baseline)
            mutation(changed)
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                validate(changed)

    def test_current_house_has_one_complete_ground_floor_and_lowered_roof(self):
        layout = self.baseline["layout"]
        self.assertEqual([v["id"] for v in layout["levels"]], [0])
        self.assertEqual(layout["levels"][0]["floors"], [layout["siteBounds"]])
        self.assertEqual(layout["interiorVolumes"], [{"level":0,"bounds":layout["buildingBounds"]}])
        self.assertEqual(layout["stairs"], [])
        env = self.baseline["presentation"]["environment"]
        roof = next(n for n in env["nodes"] if n["id"] == "environment.roof.part0")
        self.assertAlmostEqual(roof["position"][1], 2.9, places=5)
        self.assertEqual(roof["box"]["size"], [20,.2,9])
        self.assertNotIn("cellarContext",env)
        self.assertFalse(any(".floor.upper" in n["id"] or ".wall-top.upper" in n["id"] or "cellar" in n["id"] for n in env["nodes"]))

    def stair_fixture(self):
        """Reusable schema still checks a future explicit second floor, without shipping it."""
        data=copy.deepcopy(self.baseline)
        upper=copy.deepcopy(data["layout"]["levels"][0]);upper.update(id=1,elevation=3)
        upper["floors"]=[[-18,-7,-.6,2],[.6,-7,2,2],[-.6,-7,.6,-4]]
        data["layout"]["levels"].append(upper)
        data["layout"]["interiorVolumes"].append({"level":1,"bounds":data["layout"]["buildingBounds"]})
        data["layout"]["stairs"]=[{"id":0,"from":0,"to":1,"start":[0,-4],"end":[0,0],"width":1.2}]
        validate(data)
        return data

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
        mutations = [lambda d: d["layout"]["stairs"].append({"id":0,"from":0,"to":99,"start":[0,0],"end":[0,3],"width":1.2}),
                     lambda d: d["layout"]["doorways"][0]["spaces"].__setitem__(0,"missing-room"),
                     lambda d: d["presentation"]["environment"]["site"].append("missing-owner"),
                     lambda d: d["presentation"]["stage"]["bindings"].update(exitReady="missing-node")]
        for mutate in mutations:
            data = copy.deepcopy(self.baseline)
            mutate(data)
            with self.assertRaises(ValueError): validate(data)

    def test_a_floor_slab_cannot_cover_its_stair_opening(self):
        data = self.stair_fixture()
        upper = next(level for level in data["layout"]["levels"] if level["id"] == 1)
        upper["floors"].append([-0.1,-4,.1,-0.5])
        with self.assertRaisesRegex(ValueError,"Stair opening"):
            validate(data)

    def test_nearly_aligned_stair_endpoints_are_refused(self):
        data = self.stair_fixture()
        stair = data["layout"]["stairs"][0]
        stair["start"][0], stair["end"][0] = 0.8, 0.800005
        with self.assertRaisesRegex(ValueError, "Z-aligned"):
            validate(data)

    def test_structural_boxes_have_exactly_one_ancestor_section_owner(self):
        for mode in ("missing-wall-top", "duplicate-owner"):
            data = copy.deepcopy(self.baseline)
            env = data["presentation"]["environment"]
            pieces = env["section"]["pieces"]
            if mode == "missing-wall-top":
                pieces[:] = [p for p in pieces if p["node"] != "environment.shell.upper.20"]
            elif mode == "duplicate-owner":
                pieces.append(copy.deepcopy(pieces[0]))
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

    def test_runtime_structural_bounds_are_also_refused_before_export(self):
        mutations = [
            ("anchor outside site", lambda d: d["layout"]["anchors"].update(heroSpawn=[100, 100])),
            ("missing interior floor", lambda d: d["layout"].update(interiorVolumes=[
                v for v in d["layout"]["interiorVolumes"] if v["level"] != 0])),
            ("unbounded wall", lambda d: d["layout"]["levels"][0]["walls"][0].update(height=1e30)),
            ("floor outside site", lambda d: d["layout"]["levels"][0]["floors"][0].__setitem__(0, -100)),
            ("unbounded elevation", lambda d: d["layout"]["levels"][0].update(elevation=129)),
        ]
        for label, mutation in mutations:
            data = copy.deepcopy(self.baseline)
            mutation(data)
            with self.subTest(label=label), self.assertRaises(ValueError):
                validate(data)

    def test_changed_source_export_and_tool_cannot_reuse_old_receipt(self):
        for mutation in (SOURCE, OUTPUT, TOOLS[1]):
            with tempfile.TemporaryDirectory(prefix="lauder-world-proof-") as folder:
                root = Path(folder)
                for name in [SOURCE, OUTPUT, *TOOLS, "blender/levels/house/manifest.json"]:
                    target = root / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(ROOT/name,target)
                self.assertEqual(verify(root)["visualNodes"],122)
                with (root/mutation).open("ab") as stream: stream.write(b"changed")
                with self.assertRaises(ValueError): verify(root)


if __name__ == "__main__":
    unittest.main()
