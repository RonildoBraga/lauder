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
probe_loader = importlib.machinery.SourceFileLoader("sprite_probe", str(Path(__file__).with_name("sprite-probe")))
probe = importlib.util.module_from_spec(importlib.util.spec_from_loader(probe_loader.name, probe_loader))
probe_loader.exec_module(probe)
POPEN = subprocess.Popen


class RecordingTests(unittest.TestCase):
    def test_visual_comparison_has_a_matched_camera(self):
        for style in playtest.VISUAL_STYLES:
            self.assertEqual(playtest.presentation_arguments(style=style), [
                "-LauderCameraPitch", "35", "-LauderCameraProjection", "orthographic",
                "-LauderVisualStyle", style])
        self.assertEqual(playtest.presentation_arguments("30.5", "perspective"),
                         playtest.camera_arguments("30.5", "perspective"))
        for pitch, projection in (("40", None), (None, "perspective")):
            with self.assertRaisesRegex(SystemExit, "requires 35 degrees"):
                playtest.presentation_arguments(pitch, projection, "stepped")

    def test_sprite_candidate_is_explicit_and_camera_bound(self):
        self.assertEqual(playtest.presentation_arguments(sprite_pilot=True), [
            "-LauderCameraPitch", "35", "-LauderCameraProjection", "orthographic",
            "-LauderSpritePilot", "YES"])
        self.assertEqual(playtest.presentation_arguments(), [])
        for pitch, projection, style in (("40", None, None), (None, "perspective", None),
                                          (None, None, "continuous")):
            with self.assertRaisesRegex(SystemExit, "sprite pilot requires"):
                playtest.presentation_arguments(pitch, projection, style, sprite_pilot=True)

    def test_house_lighting_keeps_the_proven_fixed_camera_and_native_renderers(self):
        self.assertEqual(playtest.presentation_arguments(house_lighting=True), [
            "-LauderCameraPitch", "35", "-LauderCameraProjection", "orthographic",
            "-LauderHouseLighting", "YES"])
        for options in ({"pitch": "40"}, {"projection": "perspective"},
                        {"style": "continuous"}, {"sprite_pilot": True}, {"house_textures": True}):
            with self.assertRaisesRegex(SystemExit, "House lighting"):
                playtest.presentation_arguments(house_lighting=True, **options)

    def test_completed_play_collects_summary_and_both_traces(self):
        scenario = "outdoor-pressure"
        expected_summary = {"scenario": scenario, "passed": True}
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
                    patch.object(playtest, "start_recording", return_value=object()) as start, \
                    patch.object(playtest, "stop_recording") as stop, \
                    patch.object(playtest.time, "sleep"):
                summary, images = playtest.play("offline", scenario, output, timeout=5)

            self.assertEqual(summary, expected_summary)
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
            summary = {"renderer": "sprite-pilot", "gripMeasurement": "hidden-3D-reference-only", "frames": 1}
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
        return atlas, {"record": "resources", "renderer": "sprite-pilot",
                       "uniqueTextureResources": len(pages), "textures": textures}

    def test_sprite_resource_header_tracks_atlas_page_count_hashes_dimensions_and_bytes(self):
        with tempfile.TemporaryDirectory(prefix="lauder-sprite-resources-") as temporary:
            folder = Path(temporary)
            atlas, header = self.sprite_resources(folder)
            summary = {"renderer": "sprite-pilot", "gripMeasurement": "hidden-3D-reference-only", "frames": 0}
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

    def test_probe_capture_journal_appends_without_rewriting_earlier_evidence(self):
        with tempfile.TemporaryDirectory(prefix="lauder-probe-journal-") as temporary:
            path = Path(temporary) / "capture-index.jsonl"
            first, second = {"epoch": 0, "mesh": [1, 2, 3]}, {"epoch": 1, "mesh": [4, 5, 6]}
            probe.append_capture(path, first)
            prefix = path.read_bytes()
            probe.append_capture(path, second)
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
