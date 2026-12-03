#!/usr/bin/env python3
"""Mutation checks for declarations that several project tools consume."""

from pathlib import Path
import importlib.machinery
import importlib.util
import subprocess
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
                   if source.is_file() and (source.suffix in (".usdz", ".wav", ".png", ".rgba16f")
                       or (source.suffix == ".json" and source.is_relative_to(contracts.ROOT / "apple/sources/content")))]
        sources += [source for source in (contracts.ROOT / contracts.SPRITE_ATLAS).rglob("*") if source.is_file()]
        for source in sources:
            target = self.root / source.relative_to(contracts.ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            if str(source.relative_to(contracts.ROOT)) in contracts.SPRITE_MANIFESTS:
                shutil.copyfile(source, target)  # Page references are shared declarations.
            else:
                target.touch()  # These tests check declarations; payloads have separate checks.
        # Build declaration-only fixtures even before a new family's first real bake exists.
        # No generated runtime payload or manifest is written into the repository.
        assets = contracts.literal(self.root, "apple/scripts/preflight.py", "ASSETS")
        for name in assets:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                continue
            if name in contracts.SPRITE_MANIFESTS:
                pages = [{"file": Path(page).name} for page in assets
                         if Path(page).parent == Path(name).parent and page.endswith(".png")]
                target.write_text(json.dumps({"pages": pages}))
            else:
                target.touch()

    def change(self, path, before, after):
        file = self.root / path
        source = file.read_text()
        self.assertIn(before, source)
        file.write_text(source.replace(before, after, 1))

    def refuses(self, message):
        self.assertTrue(any(message in problem for problem in contracts.problems(self.root)))

    def register(self, name):
        self.change("apple/scripts/preflight.py", "ASSETS = (", f'ASSETS = (\n    "{name}",')

    def test_release_gate_refuses_successful_commands_with_missing_or_skipped_tests(self):
        loader = importlib.machinery.SourceFileLoader("lauder_check_contract", str(contracts.ROOT / "scripts/check"))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        check = importlib.util.module_from_spec(spec)
        loader.exec_module(check)
        passed = {"totalTestCount": 5, "passedTests": 5, "failedTests": 0, "skippedTests": 0}
        results = [passed, {**passed, "totalTestCount": 0, "passedTests": 0},
                   {**passed, "totalTestCount": 4, "passedTests": 4},
                   {**passed, "passedTests": 4, "skippedTests": 1},
                   {**passed, "passedTests": 4, "failedTests": 1}]
        for index, summary in enumerate(results):
            with self.subTest(summary=summary), patch("builtins.print"), patch.object(
                    check.subprocess, "run", return_value=subprocess.CompletedProcess(
                        [], 0, json.dumps(summary), "")):
                if index == 0:
                    check.require_release_startup_tests(self.root / "ReleaseTests.xcresult")
                else:
                    with self.assertRaises(SystemExit):
                        check.require_release_startup_tests(self.root / "ReleaseTests.xcresult")

    def test_interrupted_check_emits_masked_child_log(self):
        loader = importlib.machinery.SourceFileLoader("lauder_check_contract", str(contracts.ROOT / "scripts/check"))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        check = importlib.util.module_from_spec(spec)
        loader.exec_module(check)

        def interrupt(command, *, stdout, **kwargs):
            stdout.write("Release progress: 00000000-1111-2222-3333-444444444444 EXAMPLETEAM fixture-device\n")
            raise KeyboardInterrupt

        with patch.dict(check.os.environ, {
            "LAUDER_DEVELOPMENT_TEAM": "EXAMPLETEAM", "LAUDER_DESTINATION": "platform=iOS,id=fixture-device",
        }), patch.object(check.subprocess, "run", side_effect=interrupt), patch("builtins.print") as emitted:
            with self.assertRaises(KeyboardInterrupt):
                check.run(["fixture-child"], self.root / "interrupted.log")
        self.assertEqual(
            "".join(call.args[0] for call in emitted.call_args_list),
            "Release progress: <device-id> <signing-team> <device-id>\n",
        )

    def test_current_project_contracts_agree(self):
        self.assertEqual(contracts.problems(contracts.ROOT), [])

    def test_nested_sprite_families_have_independent_canonical_payloads(self):
        self.assertEqual(contracts.problems(self.root), [])

    def test_all_registered_sprite_manifests_are_mandatory(self):
        for name in contracts.SPRITE_MANIFESTS:
            with self.subTest(manifest=name):
                path = self.root / name
                original = path.read_bytes()
                path.unlink()
                self.refuses("Sprite manifest is missing")
                path.write_bytes(original)

    def test_each_sprite_family_rejects_orphan_pages_even_if_registered(self):
        for name in contracts.SPRITE_MANIFESTS:
            with self.subTest(manifest=name):
                extra = Path(name).parent / "orphan.png"
                path = self.root / extra
                path.touch()
                self.register(extra.as_posix())
                self.refuses("Sprite manifest pages")
                self.refuses("Sprite atlas generated files")
                path.unlink()

    def test_sprite_page_identity_cannot_escape_its_canonical_family(self):
        for name in contracts.SPRITE_MANIFESTS:
            path = self.root / name
            original = path.read_bytes()
            for reference in ("../other.png", "/tmp/other.png", "other\\page.png", "wrong-0.png"):
                with self.subTest(manifest=name, reference=reference):
                    data = json.loads(original)
                    data["pages"][0]["file"] = reference
                    path.write_text(json.dumps(data))
                    self.refuses("Sprite manifest page identity")
            path.write_bytes(original)

    def test_duplicate_or_empty_sprite_page_lists_are_rejected(self):
        for name in contracts.SPRITE_MANIFESTS:
            path = self.root / name
            original = path.read_bytes()
            for pages in ([], [{"file": f"{path.stem}-0.png"}] * 2):
                with self.subTest(manifest=name, pages=pages):
                    path.write_text(json.dumps({"pages": pages}))
                    self.refuses("Sprite manifest page")
            path.write_bytes(original)

    def test_registered_stale_sprite_copies_still_collide_in_the_bundle(self):
        for name in contracts.SPRITE_MANIFESTS:
            with self.subTest(manifest=name):
                old = Path("apple/sources/content/retired-sprites") / Path(name).name
                path = self.root / old
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
                self.register(old.as_posix())
                self.refuses("Packaged Bundle basename collision")
                path.unlink()

    def test_case_only_bundle_basename_collisions_are_rejected(self):
        extra = "sprites/atlas/enemies/sentry/MANNEQUIN-ATLAS-0.PNG"
        (self.root / extra).touch()
        self.register(extra)
        self.refuses("Packaged Bundle basename collision")

    def test_registered_notes_or_old_manifests_are_not_generated_payloads(self):
        for filename in ("notes.md", "old-atlas.json"):
            with self.subTest(filename=filename):
                extra = "sprites/atlas/environment/house/" + filename
                path = self.root / extra
                path.touch()
                self.register(extra)
                self.refuses("Sprite atlas generated files")
                path.unlink()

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

    def test_production_resources_cannot_be_excluded_from_either_configuration(self):
        project = self.root / "apple/Lauder.xcodeproj/project.pbxproj"
        original = project.read_text()
        for index in (0, 1):
            positions = list(re.finditer(r"COMPRESS_PNG_FILES = NO;", original))
            position = positions[index].end()
            project.write_text(original[:position] + '\n                EXCLUDED_SOURCE_FILE_NAMES = ("mannequin-atlas*");' + original[position:])
            self.refuses("production resource exclusions")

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
