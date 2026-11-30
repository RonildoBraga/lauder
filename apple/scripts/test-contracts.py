#!/usr/bin/env python3
"""Mutation checks for declarations that several project tools consume."""

from pathlib import Path
import json
import re
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import contracts  # noqa: E402
import preflight  # noqa: E402


class ContractTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="lauder-contracts-")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name in (
            "apple/scripts/playtest", "apple/scripts/preflight.py", "apple/scripts/make-sounds.py",
            "apple/Lauder.xcodeproj/project.pbxproj",
            "apple/sources/world/Playtest.swift", "apple/sources/world/DuelStage.swift",
        ):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(contracts.ROOT / name, target)
        sources = [source for source in (contracts.ROOT / "apple/sources").rglob("*")
                   if source.is_file() and (source.suffix in (".usdz", ".wav", ".png")
                       or (source.suffix == ".json" and source.is_relative_to(contracts.ROOT / "apple/sources/content")))]
        sources += [source for source in (contracts.ROOT / contracts.SPRITE_ATLAS).rglob("*") if source.is_file()]
        for source in sources:
            target = self.root / source.relative_to(contracts.ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            if source.name == "mannequin-atlas.json":
                shutil.copyfile(source, target)  # Page references are shared declarations.
            else:
                target.touch()  # These tests check declarations; payloads have separate checks.

    def change(self, path, before, after):
        file = self.root / path
        source = file.read_text()
        self.assertIn(before, source)
        file.write_text(source.replace(before, after, 1))

    def refuses(self, message):
        self.assertTrue(any(message in problem for problem in contracts.problems(self.root)))

    def test_current_project_contracts_agree(self):
        self.assertEqual(contracts.problems(contracts.ROOT), [])

    def test_renamed_and_reordered_script_scenarios_are_rejected(self):
        self.change("apple/scripts/playtest", '"outdoor-journey", "outdoor-defence"',
                    '"outdoor-defence", "outdoor-journey"')
        self.refuses("Python playtest scenarios/order")
        self.change("apple/scripts/playtest", '"outdoor-recovery"', '"unknown-recovery"')
        self.refuses("Python playtest scenarios/order")

    def test_missing_preflight_registration_is_rejected(self):
        self.change("apple/scripts/preflight.py", "sounds/sword-swing.wav", "sounds/missing.wav")
        self.refuses("Preflight assets")

    def test_unregistered_packaged_resource_is_rejected(self):
        (self.root / "apple/sources/content/sounds/unregistered.wav").touch()
        self.refuses("Preflight assets")
        self.refuses("CombatSound raw names")
        self.refuses("Generated sounds")

    def test_swift_sound_raw_name_must_match_its_file(self):
        self.change("apple/sources/world/DuelStage.swift", 'case strikeBody = "strike-body"',
                    'case strikeBody = "different-body"')
        self.refuses("CombatSound raw names")

    def test_unregistered_runtime_model_outside_content_is_rejected(self):
        (self.root / "apple/sources/world/retired.usdz").touch()
        self.refuses("Preflight assets")

    def test_animation_resources_need_preflight_registration(self):
        (self.root / "apple/sources/content/unregistered-animation.json").touch()
        self.refuses("Preflight assets")

    def test_missing_animation_payload_is_rejected(self):
        (self.root / "apple/sources/content/mannequin.json").unlink()
        self.refuses("Preflight assets")

    def test_debug_and_release_must_each_preserve_validated_png_bytes(self):
        project = self.root / "apple/Lauder.xcodeproj/project.pbxproj"
        original = project.read_text()
        for flag in ("COMPRESS_PNG_FILES", "STRIP_PNG_TEXT"):
            setting = f"{flag} = NO;"
            positions = [match.start() for match in re.finditer(setting, original)]
            self.assertEqual(len(positions), 2)
            for name, position in zip(("Debug", "Release"), positions):
                with self.subTest(configuration=name, flag=flag):
                    project.write_text(original[:position] + f"{flag} = YES;" + original[position + len(setting):])
                    self.refuses(f"App {name}: {flag}")

    def test_missing_app_png_preservation_setting_is_rejected(self):
        project = self.root / "apple/Lauder.xcodeproj/project.pbxproj"
        original = project.read_text()
        for flag in ("COMPRESS_PNG_FILES", "STRIP_PNG_TEXT"):
            setting = f"{flag} = NO;"
            for name, match in zip(("Debug", "Release"), re.finditer(setting, original)):
                with self.subTest(configuration=name, flag=flag):
                    project.write_text(original[:match.start()] + original[match.end():])
                    self.refuses(f"App {name}: {flag}")

    def test_png_resources_need_preflight_registration(self):
        (self.root / "apple/sources/world/unregistered.png").touch()
        self.refuses("Preflight assets")

    def test_sprite_page_references_and_missing_payloads_are_rejected(self):
        atlas = self.root / contracts.SPRITE_ATLAS / "mannequin-atlas.json"
        data = json.loads(atlas.read_text())
        data["pages"][0]["file"] = "missing.png"
        atlas.write_text(json.dumps(data))
        self.refuses("Sprite manifest pages")
        (atlas.parent / "mannequin-atlas-0.png").unlink()
        self.refuses("Preflight assets")

    def test_shared_atlas_folder_packages_registered_payloads_only(self):
        # Xcode copies every file in the synchronised folder, so notes or tools there would ship.
        (self.root / contracts.SPRITE_ATLAS / "notes.md").touch()
        self.refuses("Preflight assets")
        self.refuses(f"'{contracts.SPRITE_ATLAS}/notes.md'")

    def test_stale_atlas_copy_at_the_old_resource_location_is_rejected(self):
        for name in ("mannequin-atlas-0.png", "mannequin-atlas.json"):
            with self.subTest(name=name):
                old = self.root / "apple/sources/content/sprites" / name
                old.parent.mkdir(parents=True, exist_ok=True)
                old.touch()
                self.refuses("Preflight assets")
                self.refuses(f"'apple/sources/content/sprites/{name}'")
                old.unlink()

    def test_app_must_synchronise_only_the_shared_atlas_folder(self):
        project = "apple/Lauder.xcodeproj/project.pbxproj"
        original = (self.root / project).read_text()
        for before, after in (
            ("A50000000000000000000002 /* sources */, A50000000000000000000008 /* atlas */);",
             "A50000000000000000000002 /* sources */);"),
            ("path = ../sprites/atlas;", "path = ../sprites;"),
        ):
            with self.subTest(after=after):
                (self.root / project).write_text(original)
                self.change(project, before, after)
                self.refuses("App synchronised folders")

    def test_png_pointer_and_invalid_header_stop_preflight_without_native_tools(self):
        image = self.root / "fixture.png"
        with patch.object(preflight, "ROOT", self.root), patch.object(preflight, "ASSETS", ("fixture.png",)):
            for payload in (b"version https://git-lfs.github.com/spec/v1\n", b"not a PNG"):
                image.write_bytes(payload)
                with self.assertRaises(SystemExit):
                    preflight.check_assets()

    def test_changed_swift_declaration_shape_fails_closed(self):
        self.change("apple/sources/world/Playtest.swift", "static let scenarios:",
                    "static let renamedScenarios:")
        with self.assertRaisesRegex(ValueError, "expected named scenarios"):
            contracts.problems(self.root)

    def test_unread_scenario_expression_fails_closed(self):
        self.change("apple/sources/world/Playtest.swift", '("outdoor-defence", defence)',
                    '("outdoor-defence", Routes.defence)')
        with self.assertRaisesRegex(ValueError, "expected named scenarios"):
            contracts.problems(self.root)

    def test_extra_swift_sound_case_cannot_escape_resource_validation(self):
        self.change("apple/sources/world/DuelStage.swift", 'case strikeBody = "strike-body"',
                    'case strikeBody = "strike-body"\n  case extraSound')
        self.refuses("CombatSound raw names")

    def test_duplicate_python_registry_definition_fails_closed(self):
        path = self.root / "apple/scripts/playtest"
        path.write_text(path.read_text() + '\nSCENARIOS = ["new-route"]\n')
        with self.assertRaisesRegex(ValueError, "expected one SCENARIOS declaration"):
            contracts.problems(self.root)

    def test_python_declarations_are_read_without_executing_modules(self):
        path = self.root / "apple/scripts/playtest"
        path.write_text('raise RuntimeError("do not execute")\n' + path.read_text())
        self.assertEqual(contracts.problems(self.root), [])


if __name__ == "__main__":
    unittest.main()
