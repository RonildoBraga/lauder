#!/usr/bin/env python3
"""Offline recording lifecycle regressions using owned child pipes, without Simulator."""

import importlib.machinery
import importlib.util
import json
import copy
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("playtest", str(Path(__file__).with_name("playtest")))
playtest = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(playtest)
house_loader = importlib.machinery.SourceFileLoader("house_capture", str(Path(__file__).with_name("house-pilot")))
house = importlib.util.module_from_spec(importlib.util.spec_from_loader(house_loader.name, house_loader))
house_loader.exec_module(house)
POPEN = subprocess.Popen


class RecordingTests(unittest.TestCase):
    def test_retired_renderers_and_camera_modes_are_not_command_options(self):
        for tool in ("play", "playtest"):
            for flag in ("--sprite-pilot", "--house-textures", "--house-lighting",
                         "--visual-style", "--camera-pitch", "--camera-projection"):
                with self.subTest(tool=tool, flag=flag):
                    result = subprocess.run([sys.executable, "-I", "-B", str(Path(__file__).with_name(tool)), flag],
                                            capture_output=True, text=True)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn("unrecognized arguments", result.stderr)

    def test_production_capture_help_imports_without_site_paths_or_asset_loading(self):
        result = subprocess.run([sys.executable, "-I", "-B", str(Path(__file__).with_name("house-pilot")), "--help"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--export-sprites", result.stdout)
        for flag in ("--export-layout", "--scene-sprites"):
            self.assertNotIn(flag, result.stdout)

    def test_geometry_export_bootstraps_without_production_atlases_or_light_field(self):
        with tempfile.TemporaryDirectory(prefix="lauder-export-bootstrap-") as temporary:
            root = Path(temporary)
            app = root / "Lauder.app"
            app.mkdir()
            for name in ("house-level.json", "mannequin.json"):
                source = root / "apple/sources/content" / name
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_bytes(b"{}")
                (app / name).write_bytes(b"{}")
            with patch.object(house, "ROOT", root):
                self.assertEqual(set(house.bundle_inputs(app, exporting=True)), {
                    "apple/sources/content/house-level.json", "apple/sources/content/mannequin.json"})
                with self.assertRaisesRegex(ValueError, "missing or stale"):
                    house.bundle_inputs(app, exporting=False)
                (app / "house-level.json").write_bytes(b'{"stale":true}')
                with self.assertRaisesRegex(ValueError, "missing or stale"):
                    house.bundle_inputs(app, exporting=True)

    def test_static_capture_requires_fresh_view_token_fixed_camera_and_rule_clock(self):
        ready = {"view": "entrance", "token": "current", "staticFixture": True,
                 "ruleClock": 0, "initialRuleClock": 0, "cameraPitch": 35,
                 "projection": "orthographic", "validationErrors": [],
                 "fixtureKind": "house", "sceneSpritesEnabled": True, "houseSpritePieces": 131}
        house.validate_ready(ready, "current", "entrance")
        for key, value in [("token", "old"), ("view", "cellar"), ("staticFixture", False),
                           ("ruleClock", 1), ("cameraPitch", 40), ("projection", "perspective"),
                           ("validationErrors", ["bad section"]), ("sceneSpritesEnabled", False),
                           ("houseSpritePieces", 0)]:
            with self.subTest(field=key), self.assertRaises(ValueError):
                house.validate_ready({**ready, key: value}, "current", "entrance")

    def test_static_capture_binds_monolithic_or_split_debug_code_and_actual_installation(self):
        with tempfile.TemporaryDirectory(prefix="lauder-house-capture-code-") as temporary:
            root = Path(temporary)
            monolithic = root / "monolithic.app"
            monolithic.mkdir()
            (monolithic / "Lauder").write_bytes(b"debug-code LauderHouseCaptureToken")
            hashes, found = house.debug_code(monolithic, "Lauder")
            self.assertEqual(found, ["Lauder"])
            house.installed_code_matches(monolithic, hashes)
            split = root / "split.app"
            split.mkdir()
            (split / "Lauder").write_bytes(b"launcher-stub")
            (split / "Lauder.debug.dylib").write_bytes(b"debug-code LauderHouseCaptureToken")
            hashes, found = house.debug_code(split, "Lauder")
            self.assertEqual(found, ["Lauder.debug.dylib"])
            house.installed_code_matches(split, hashes)
            (split / "Lauder.debug.dylib").write_bytes(b"changed-debug-code LauderHouseCaptureToken")
            with self.assertRaisesRegex(ValueError, "Installed app code differs"):
                house.installed_code_matches(split, hashes)
            release = root / "release.app"
            release.mkdir()
            (release / "Lauder").write_bytes(b"release-code-without-capture")
            (release / "resource.json").write_bytes(b"LauderHouseCaptureToken")
            (release / "unrelated.dylib").write_bytes(b"LauderHouseCaptureToken")
            with self.assertRaisesRegex(ValueError, "does not contain the Debug"):
                house.debug_code(release, "Lauder")

    def test_completed_play_collects_summary_and_both_traces(self):
        scenario = "outdoor-pressure"
        expected_summary = {"scenario": scenario, "passed": True, "frames": 1,
                            "sceneSpriteFrames": 1, "houseSpritePieces": 131,
                            "sentryResourceFamilies": 1, "sceneSpriteRGBABytes": 1024}
        payloads = {
            "summary.json": json.dumps(expected_summary).encode(),
            "trace.csv": b"seconds,heroX,heroZ\n1,2,3\n",
            "opponents.csv": b"seconds,id,health\n1,0,160\n1,1,136\n",
        }
        with tempfile.TemporaryDirectory(prefix="lauder-collection-test-") as temporary:
            root = Path(temporary)
            documents = root / "Documents/playtest"
            results = documents / scenario
            output = root / "collected"
            output.mkdir()

            def native(command, **_options):
                self.assertEqual(command[:2], ["xcrun", "simctl"])
                self.assertIn(command[2], ("terminate", "launch"))
                if command[2] == "launch":
                    results.mkdir(parents=True)
                    for name, data in payloads.items():
                        (results / name).write_bytes(data)
                return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

            with patch.object(playtest, "documents", return_value=documents), \
                    patch.object(playtest, "run", side_effect=native) as run, \
                    patch.object(playtest, "collect_sprite_trace") as collect, \
                    patch.object(playtest, "start_recording", return_value=object()) as start, \
                    patch.object(playtest, "stop_recording") as stop, \
                    patch.object(playtest.time, "sleep"):
                summary, images = playtest.play("offline", scenario, output, timeout=5)

            self.assertEqual(summary, expected_summary)
            collect.assert_called_once_with(results / "sprite-trace.jsonl",
                output / f"{scenario}-sprite-trace.jsonl", expected_summary)
            self.assertEqual(images, [])
            self.assertEqual({path.name for path in output.iterdir()},
                             {f"{scenario}-{name}" for name in payloads})
            for name, data in payloads.items():
                self.assertEqual((output / f"{scenario}-{name}").read_bytes(), data)
            start.assert_called_once_with("offline", output / f"{scenario}.mp4")
            stop.assert_called_once_with(start.return_value)
            self.assertEqual([call.args[0][2] for call in run.call_args_list],
                             ["terminate", "launch", "terminate"])

    def test_sprite_collection_rejects_missing_stale_and_control_evidence(self):
        with tempfile.TemporaryDirectory(prefix="lauder-sprite-collection-") as temporary:
            source, destination = (Path(temporary) / name for name in ("input.jsonl", "kept.jsonl"))
            summary = {"renderer": "scene-sprites", "gripMeasurement": "hidden-3D-reference-only", "frames": 1}
            atlas, header = self.sprite_resources(Path(temporary))
            frame = {"record": "frame", "enabled": True, "calibration": False,
                     "frame": "idle.d0.s0", "boundFrame": "idle.d0.s0",
                     "geometryMode": "depth-mesh", "meshFrame": "idle.d0.s0",
                     "meshVertexCount": 504, "meshTriangleCount": 252, "meshSHA256": "f" * 64,
                     "page": 2, "pageHash": "c" * 64}
            with self.assertRaisesRegex(SystemExit, "no sprite trace"):
                playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            def save(records):
                source.write_text("\n".join(json.dumps(r) for r in records) + "\n")
            save([header, frame])
            playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            self.assertEqual(source.read_bytes(), destination.read_bytes())
            with self.assertRaisesRegex(SystemExit, "wrong renderer"):
                playtest.collect_sprite_trace(source, destination, {"renderer": "3d"}, atlas_path=atlas)
            for changed in ({"enabled": False}, {"boundFrame": "run.d0.s0"}, {"calibration": True},
                            {"frame": None, "boundFrame": None}, {"frame": "", "boundFrame": ""}):
                save([header, {**frame, **changed}])
                with self.assertRaisesRegex(SystemExit, "card bindings"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            save([header, {"record": "frame", "enabled": True}])
            with self.assertRaisesRegex(SystemExit, "card bindings"):
                playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            save([header, frame])
            with self.assertRaisesRegex(SystemExit, "card bindings"):
                playtest.collect_sprite_trace(source, destination, {**summary, "frames": 2}, atlas_path=atlas)
            save([header])
            with self.assertRaisesRegex(SystemExit, "card bindings"):
                playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)

            for changed in ({"geometryMode": "flat-card-control"}, {"meshFrame": "run.d0.s0"},
                            {"meshVertexCount": 4}, {"meshTriangleCount": 2},
                            {"frame": "unknown", "boundFrame": "unknown"}):
                save([header, {**frame, **changed}])
                with self.assertRaisesRegex(SystemExit, "depth mesh bindings"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            for changed in ({"page": 0}, {"pageHash": "a" * 64}):
                save([header, {**frame, **changed}])
                with self.assertRaisesRegex(SystemExit, "texture page binding"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            for changed in ({"meshSHA256": None}, {"meshSHA256": "invalid"}):
                save([header, {**frame, **changed}])
                with self.assertRaisesRegex(SystemExit, "mesh digest"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            save([header, frame, {**frame, "meshSHA256": "a" * 64}])
            with self.assertRaisesRegex(SystemExit, "mesh digest"):
                playtest.collect_sprite_trace(source, destination, {**summary, "frames": 2}, atlas_path=atlas)

    def sprite_resources(self, folder):
        pages = [{"file": f"mannequin-atlas-{i}.png", "size": [128, 64 + i * 4],
                  "sha256": character * 64} for i, character in enumerate("abc")]
        textures = [{"file": page["file"], "sha256": page["sha256"], "width": page["size"][0],
                     "height": page["size"][1], "depth": 1, "arrayLength": 1, "mipmapLevelCount": 1,
                     "logicalTexelBytes": page["size"][0] * page["size"][1] * 4} for page in pages]
        atlas = folder / "atlas.json"
        atlas.write_text(json.dumps({"version": 2, "pages": pages,
            "rgba8BaseBytes": sum(t["logicalTexelBytes"] for t in textures),
            "frames": [{"id": "idle.d0.s0", "page": 2, "boxes": [{}] * 21}]}))
        return atlas, {"record": "resources", "renderer": "scene-sprites",
                       "uniqueTextureResources": len(pages), "textures": textures}

    def test_sprite_resource_header_tracks_atlas_page_count_hashes_dimensions_and_bytes(self):
        with tempfile.TemporaryDirectory(prefix="lauder-sprite-resources-") as temporary:
            folder = Path(temporary)
            atlas, header = self.sprite_resources(folder)
            summary = {"renderer": "scene-sprites", "gripMeasurement": "hidden-3D-reference-only", "frames": 0}
            source, destination = folder / "trace.jsonl", folder / "kept.jsonl"
            # No frames are intentionally supplied: the resource contract must pass before
            # the later route gate rejects the absent gameplay evidence.
            source.write_text(json.dumps(header) + "\n")
            with self.assertRaisesRegex(SystemExit, "card bindings"):
                playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            mutations = [("file", "wrong.png"), ("sha256", "0" * 64), ("width", 129),
                         ("height", 70), ("logicalTexelBytes", 0), ("mipmapLevelCount", 2)]
            for key, value in mutations:
                changed = copy.deepcopy(header)
                changed["textures"][2][key] = value
                source.write_text(json.dumps(changed) + "\n")
                with self.assertRaisesRegex(SystemExit, "loaded texture"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)
            for key, value in [("uniqueTextureResources", 2), ("textures", header["textures"][:2])]:
                source.write_text(json.dumps({**header, key: value}) + "\n")
                with self.assertRaisesRegex(SystemExit, "resource header"):
                    playtest.collect_sprite_trace(source, destination, summary, atlas_path=atlas)

    def test_static_capture_journal_preserves_earlier_evidence(self):
        with tempfile.TemporaryDirectory(prefix="lauder-probe-journal-") as temporary:
            path = Path(temporary) / "capture-index.jsonl"
            first, second = {"epoch": 0, "mesh": [1, 2, 3]}, {"epoch": 1, "mesh": [4, 5, 6]}
            house.append_capture(path, first)
            prefix = path.read_bytes()
            house.append_capture(path, second)
            self.assertTrue(path.read_bytes().startswith(prefix))
            self.assertEqual([json.loads(line) for line in path.read_text().splitlines()], [first, second])

    def setUp(self):
        self.children = []

    def tearDown(self):
        for child in self.children:
            if child.poll() is None:
                child.kill()
            child.wait(timeout=5)
            child.stdout.close()

    def start(self, script, timeout=0.1):
        def launch(_command, **options):
            child = POPEN([sys.executable, "-u", "-c", script], **options)
            self.children.append(child)
            return child

        with patch.object(playtest.subprocess, "Popen", side_effect=launch):
            return playtest.start_recording("offline", "unused.mp4", timeout=timeout)

    def assert_start_fails(self, script):
        started = time.monotonic()
        with self.assertRaisesRegex(SystemExit, "Screen recording did not start"):
            self.start(script)
        self.assertLess(time.monotonic() - started, 2)
        self.assertIsNotNone(self.children[0].returncode, "startup failure must reap its child")
        self.assertTrue(self.children[0].stdout.closed)

    def test_silent_output_times_out_and_reaps_the_child(self):
        self.assert_start_fails("import time; time.sleep(5)")
        self.assertLess(self.children[0].returncode, 0, "do not wait for the child's natural exit")

    def test_partial_start_message_without_newline_times_out(self):
        self.assert_start_fails(
            "import sys, time; sys.stdout.write('Recording starte'); sys.stdout.flush(); time.sleep(5)")

    def test_split_start_message_without_newline_succeeds(self):
        child = self.start(
            "import sys, time; sys.stdout.write('Recording '); sys.stdout.flush(); "
            "time.sleep(0.02); sys.stdout.write('started'); sys.stdout.flush(); time.sleep(5)",
            timeout=3)
        self.assertIs(child, self.children[0])
        self.assertIsNone(child.returncode)
        playtest.stop_recording(child, timeout=1)
        self.assertIsNotNone(child.returncode)
        self.assertTrue(child.stdout.closed)

    def test_early_exit_with_unterminated_diagnostic_fails_and_is_reaped(self):
        self.assert_start_fails(
            "import sys; sys.stdout.write('Recording unavailable'); sys.stdout.flush(); sys.exit(9)")

    def test_stdout_eof_while_process_lives_fails_without_waiting_for_deadline(self):
        self.assert_start_fails("import os, time; os.close(1); os.close(2); time.sleep(5)")

    def test_shutdown_kills_and_reaps_a_child_that_ignores_interrupt(self):
        child = self.start(
            "import signal, sys, time; signal.signal(signal.SIGINT, signal.SIG_IGN); "
            "sys.stdout.write('Recording started\\n'); sys.stdout.flush(); time.sleep(5)",
            timeout=3)
        started = time.monotonic()
        playtest.stop_recording(child, timeout=0.05)
        self.assertLess(time.monotonic() - started, 2)
        self.assertIsNotNone(child.returncode, "kill must be followed by a bounded wait")
        self.assertLess(child.returncode, 0)
        self.assertTrue(child.stdout.closed)


if __name__ == "__main__":
    unittest.main()
