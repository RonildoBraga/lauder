#!/usr/bin/env python3
"""Portable sunset profile and capture-provenance controls; no Blender or app tools."""
import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from lighting.profile import (PROFILE_TOOL, WORLD_SOURCE, linear, load_profile, resolve_recipe,
                              srgb, validate_capture_lights, validate_profile)


class ProfileTests(unittest.TestCase):
    def profile(self):
        return {"version": 1, "id": "sunset", "exposure": .63,
                "key": {"direction": [0, -1, 0], "colour": [1, .74, .48], "energy": 3.4},
                "fill": {"direction": [-1, 0, 0], "colour": [.62, .74, 1], "energy": 1.2}}

    def test_valid_profile_and_srgb_roundtrip(self):
        profile = self.profile()
        self.assertIs(validate_profile(profile), profile)
        for value in (0, .0001, .04, .48, .62, .74, 1):
            self.assertAlmostEqual(srgb(linear(value)), value, places=12)

    def test_missing_extra_nonfinite_and_out_of_range_channels_are_rejected(self):
        mutations = [lambda p: p.pop("fill"), lambda p: p.update(version=True),
                     lambda p: p.update(id="other"), lambda p: p.update(exposure=4.01),
                     lambda p: p.update(exposure=float("nan")), lambda p: p.update(ambient=1),
                     lambda p: p["key"].update(direction=[0,0,0]),
                     lambda p: p["key"].update(direction=[0,float("inf"),0]),
                     lambda p: p["key"].update(direction=[0,-1]),
                     lambda p: p["key"].update(colour=[1,True,1]),
                     lambda p: p["key"].update(colour=[1,1,1.01]),
                     lambda p: p["key"].update(energy=0),
                     lambda p: p["fill"].update(energy=20.01),
                     lambda p: p["fill"].update(energy=float("nan")),
                     lambda p: p["fill"].update(shadows=True)]
        for mutation in mutations:
            profile = self.profile()
            mutation(profile)
            with self.subTest(mutation=mutation), self.assertRaises(ValueError): validate_profile(profile)

    def test_checked_world_is_the_only_recipe_lighting_source(self):
        with tempfile.TemporaryDirectory(prefix="lauder-lighting-profile-") as folder:
            root = Path(folder)
            world = root / WORLD_SOURCE
            world.parent.mkdir(parents=True)
            profile = self.profile()
            world.write_text(json.dumps({"version": 2, "id": "house", "lighting": profile}))
            recipe = {"lightingSource": WORLD_SOURCE, "render": {"samples": 16}}
            effective = resolve_recipe(recipe, root)
            self.assertEqual(recipe["render"], {"samples": 16})
            self.assertEqual(effective["render"]["key"], {"position": [0,1,0], "colour": [1,.74,.48], "energy": 3.4})
            self.assertEqual(effective["render"]["exposure"], .63)
            self.assertEqual(load_profile(root), profile)
            for field in ("key", "fill", "exposure"):
                duplicate = copy.deepcopy(recipe)
                duplicate["render"][field] = 0
                with self.assertRaisesRegex(ValueError, "duplicated"): resolve_recipe(duplicate, root)
            with self.assertRaises(ValueError): resolve_recipe({"render": {}}, root)
            with self.assertRaises(ValueError): load_profile(root, "../other.json")
            world.write_text(json.dumps({"version": 1, "id": "house", "lighting": profile}))
            with self.assertRaises(ValueError): resolve_recipe(recipe, root)

    def test_actual_capture_colour_energy_and_emission_direction_are_independently_checked(self):
        profile = self.profile()
        render = {name: {"position": [-v for v in profile[name]["direction"]],
                         "colour": profile[name]["colour"], "energy": profile[name]["energy"]}
                  for name in ("key", "fill")}
        actual = {name: copy.deepcopy(profile[name]) for name in ("key", "fill")}
        validate_capture_lights(actual, render)
        for name in ("key", "fill"):
            for field, value in (("energy", 4.5), ("direction", [0,0,-1]), ("colour", [1,1,1])):
                changed = copy.deepcopy(actual)
                changed[name][field] = value
                with self.subTest(name=name, field=field), self.assertRaises(ValueError):
                    validate_capture_lights(changed, render)

    def test_neutral_actor_capture_fingerprints_profile_without_world_coupling(self):
        root = Path(__file__).resolve().parents[2]
        sys.path.insert(0, str(root / "sprites/scripts"))
        import validate
        for actor in ("hero", "sentry"):
            recipe = json.loads((root / validate.family(actor)["recipe"]).read_text())
            self.assertIn(PROFILE_TOOL, validate.inputs(recipe))
            self.assertNotIn(WORLD_SOURCE, validate.inputs(recipe))
            effective=resolve_recipe(recipe,root)
            self.assertEqual(effective["render"]["key"]["colour"],[1,1,1])
            self.assertEqual(effective["render"]["fill"]["colour"],[1,1,1])
            self.assertEqual(effective["render"]["exposure"],0)


if __name__ == "__main__":
    unittest.main()
