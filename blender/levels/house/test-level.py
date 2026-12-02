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
        node=next(n for n in data['presentation']['environment']['nodes'] if n['id']=='environment.wall-top.ground.6')
        node['spriteID']=None
        with self.assertRaises(ValueError):validate(data)

    def test_current_saved_source_and_checked_output_match(self):
        proof = verify()
        self.assertEqual(proof["levels"], 3)
        self.assertEqual(proof["stairs"], 2)
        self.assertEqual(proof["visualNodes"], 180)

    def test_medicine_and_package_have_distinct_supported_floor_ownership(self):
        layout = self.baseline["layout"]
        self.assertEqual(layout["anchorLevels"]["healing"], 1)
        self.assertEqual(layout["anchorLevels"]["supplies"], -1)
        self.assertEqual(layout["anchors"]["healingPosition"], [-10, -4])
        self.assertEqual(layout["anchors"]["suppliesPosition"], [-12.5, -4])
        self.assertEqual(layout["areas"]["healingArea"], [-10.7, -4.7, -9.3, -3.3])
        self.assertEqual(layout["areas"]["suppliesArea"], [-13.2, -4.7, -11.8, -3.3])
        mutations = [lambda d: d["layout"]["anchors"].pop("suppliesPosition"),
                     lambda d: d["layout"]["areas"].pop("suppliesArea"),
                     lambda d: d["layout"]["anchorLevels"].pop("supplies"),
                     lambda d: d["layout"]["anchors"]["healingPosition"].__setitem__(0, 40),
                     lambda d: d["layout"]["areas"].update(healingArea=[0,-3,1,-1]),
                     lambda d: d["layout"]["anchorLevels"].update(supplies=99)]
        def cover_stair_hole(data):
            data["layout"]["anchors"]["healingPosition"] = [.5, -2]
            data["layout"]["areas"]["healingArea"] = [0,-3,1,-1]
        mutations.append(cover_stair_hole)
        for mutation in mutations:
            changed = copy.deepcopy(self.baseline)
            mutation(changed)
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                validate(changed)

    def test_current_house_floors_and_shells_share_the_ground_footprint(self):
        layout = self.baseline["layout"]
        footprint = layout["buildingBounds"]
        self.assertEqual({v["level"] for v in layout["interiorVolumes"]}, {-1, 0, 1})
        for volume in layout["interiorVolumes"]:
            self.assertEqual(volume["bounds"], footprint)
        levels = {level["id"]: level for level in layout["levels"]}
        def shell_extent(level):
            walls = [wall["bounds"] for wall in level["walls"] if wall["role"] == "shell"]
            return [min(w[0] for w in walls), min(w[1] for w in walls),
                    max(w[2] for w in walls), max(w[3] for w in walls)]
        ground = shell_extent(levels[0])
        expected_sides = sorted([
            [ground[0], ground[1], footprint[0], ground[3]],
            [footprint[2], ground[1], ground[2], ground[3]],
            [footprint[0], ground[1], footprint[2], footprint[1]],
            [footprint[0], footprint[3], footprint[2], ground[3]],
        ])
        for identity in (-1, 1):
            sides = sorted(wall["bounds"] for wall in levels[identity]["walls"] if wall["role"] == "shell")
            self.assertEqual(len(sides), 4)
            for actual_side, expected_side in zip(sides, expected_sides):
                for actual, expected in zip(actual_side, expected_side):
                    self.assertAlmostEqual(actual, expected, places=5)
            for actual, expected in zip(shell_extent(levels[identity]), ground):
                self.assertAlmostEqual(actual, expected, places=5)
            for wall in levels[identity]["walls"]:
                x0, z0, x1, z1 = wall["bounds"]
                self.assertTrue(any(abs(a-b) < 0.00001 for a,b in (
                    (x1,footprint[0]), (x0,footprint[2]),
                    (z1,footprint[1]), (z0,footprint[3]))))
            patches = levels[identity]["floors"]
            for index, floor in enumerate(patches):
                self.assertTrue(floor[0] >= footprint[0] and floor[1] >= footprint[1]
                                and floor[2] <= footprint[2] and floor[3] <= footprint[3])
                for other in patches[index+1:]:
                    self.assertTrue(min(floor[2],other[2])-max(floor[0],other[0]) <= .00001
                                    or min(floor[3],other[3])-max(floor[1],other[1]) <= .00001)
        area = lambda r: (r[2]-r[0])*(r[3]-r[1])
        self.assertAlmostEqual(sum(area(r) for r in levels[-1]["floors"]), area(footprint), places=5)
        up = next(s for s in layout["stairs"] if s["to"] == 1)
        stair_hole = up["width"]*abs(up["end"][1]-up["start"][1])
        self.assertAlmostEqual(sum(area(r) for r in levels[1]["floors"]), area(footprint)-stair_hole, places=5)
        env = self.baseline["presentation"]["environment"]
        roof_parts = [n for n in env["nodes"] if n["parent"] == env["roof"]]
        self.assertEqual([n["id"] for n in roof_parts], ["environment.roof.part0"])
        self.assertEqual(roof_parts[0]["box"]["size"], [footprint[2]-footprint[0], .2, footprint[3]-footprint[1]])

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
                     lambda d: d["presentation"]["environment"]["site"].append("missing-owner"),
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

    def test_structural_boxes_have_exactly_one_ancestor_section_owner(self):
        for mode in ("missing-wall-top", "duplicate-owner", "overlapping-stair-owners"):
            data = copy.deepcopy(self.baseline)
            env = data["presentation"]["environment"]
            pieces = env["section"]["pieces"]
            if mode == "missing-wall-top":
                pieces[:] = [p for p in pieces if p["node"] != "environment.wall-top.ground.6"]
            elif mode == "duplicate-owner":
                pieces.append(copy.deepcopy(pieces[0]))
            else:
                group = env["stairs"][0]["node"]
                child = next(n["id"] for n in env["nodes"] if n["parent"] == group and n.get("box") is not None)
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

    def test_runtime_structural_bounds_are_also_refused_before_export(self):
        mutations = [
            ("anchor outside site", lambda d: d["layout"]["anchors"].update(heroSpawn=[100, 100])),
            ("missing interior floor", lambda d: d["layout"].update(interiorVolumes=[
                v for v in d["layout"]["interiorVolumes"] if v["level"] != 1])),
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
                self.assertEqual(verify(root)["visualNodes"],180)
                with (root/mutation).open("ab") as stream: stream.write(b"changed")
                with self.assertRaises(ValueError): verify(root)


if __name__ == "__main__":
    unittest.main()
