#!/usr/bin/env python3
"""Mutation checks for declarations that several project tools consume."""

from pathlib import Path
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import contracts  # noqa: E402


class ContractTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="lauder-contracts-")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name in (
            "apple/scripts/playtest", "apple/scripts/preflight.py", "apple/scripts/make-sounds.py",
            "apple/sources/world/Playtest.swift", "apple/sources/world/DuelStage.swift",
        ):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(contracts.ROOT / name, target)
        for source in (contracts.ROOT / "apple/sources").rglob("*"):
            if source.is_file() and (source.suffix in (".usdz", ".wav")
                    or (source.suffix == ".json" and source.is_relative_to(contracts.ROOT / "apple/sources/content"))):
                target = self.root / source.relative_to(contracts.ROOT)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.touch()  # These tests check declarations; preflight checks payloads.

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
