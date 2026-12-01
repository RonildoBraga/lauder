#!/usr/bin/env python3
"""Mutation tests for the sound library check and the import's levelling; standard library only, no ffmpeg."""

import array
import copy
import hashlib
import json
import math
from pathlib import Path
import struct
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import ingest
import validate

SOURCE = {
    "title": "Test pack", "author": "Someone", "licence": "CC0-1.0",
    "page": "https://example.org/pack", "download": "https://example.org/pack.zip",
    "sha256": "0" * 64, "retrieved": "2026-12-01",
}


def wav(samples, channels=1, rate=44100, bits=16, extra=b""):
    data = struct.pack(f"<{len(samples)}h", *samples)
    fmt = struct.pack("<HHIIHH", 1, channels, rate, rate * channels * bits // 8, channels * bits // 8, bits)
    body = b"WAVE" + b"fmt " + struct.pack("<I", len(fmt)) + fmt + extra + b"data" + struct.pack("<I", len(data)) + data
    return b"RIFF" + struct.pack("<I", len(body)) + body


def tone(peak_dbfs=-1.0, count=441):
    amplitude = round(32767 * 10 ** (peak_dbfs / 20))
    return [round(amplitude * math.sin(2 * math.pi * index / 44.1)) for index in range(count)]


class LibraryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lauder-sounds-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "sounds/library").mkdir(parents=True)
        self.manifest = {
            "schema": 1, "format": {"channels": 1, "rate": 44100, "bits": 16, "peak_dbfs": -1.0},
            "sources": {"pack": dict(SOURCE)}, "sounds": [],
        }
        self.add("door-open.wav", wav(tone()))

    def add(self, name, data, source="pack"):
        (self.root / "sounds/library" / name).write_bytes(data)
        self.manifest["sounds"].append({
            "file": name, "moment": "door", "source": source, "original": "OGG/doorOpen.ogg",
            "original_sha256": "1" * 64, "sha256": hashlib.sha256(data).hexdigest(),
        })

    def problems(self):
        (self.root / "sounds/library.json").write_text(json.dumps(self.manifest))
        return validate.validate(self.root)

    def assertProblem(self, fragment):
        problems = self.problems()
        self.assertTrue(any(fragment in problem for problem in problems), problems)

    def test_a_matching_library_passes(self):
        self.assertEqual(self.problems(), [])

    def test_an_empty_library_passes(self):
        self.manifest["sounds"], self.manifest["sources"] = [], {}
        (self.root / "sounds/library/door-open.wav").unlink()
        self.assertEqual(self.problems(), [])

    def test_a_file_missing_from_the_manifest_fails(self):
        (self.root / "sounds/library/stray.wav").write_bytes(wav(tone()))
        self.assertProblem("stray.wav: not listed")

    def test_a_listed_file_that_is_missing_fails(self):
        (self.root / "sounds/library/door-open.wav").unlink()
        self.assertProblem("listed but missing")

    def test_a_changed_file_fails_its_hash(self):
        (self.root / "sounds/library/door-open.wav").write_bytes(wav(tone(count=442)))
        self.assertProblem("sha256 does not match")

    def test_a_non_commercial_licence_fails(self):
        self.manifest["sources"]["pack"]["licence"] = "CC-BY-NC-4.0"
        self.assertProblem("is not one of")

    def test_a_metadata_chunk_fails(self):
        self.manifest["sounds"].clear()
        listing = b"INFO" + b"IART" + struct.pack("<I", 6) + b"Name\x00\x00"
        self.add("door-open.wav", wav(tone(), extra=b"LIST" + struct.pack("<I", len(listing)) + listing))
        self.assertProblem("chunks must be exactly fmt and data")

    def test_stereo_fails(self):
        self.manifest["sounds"].clear()
        self.add("door-open.wav", wav(tone(count=882), channels=2))
        self.assertProblem("16-bit mono PCM at 44100 Hz")

    def test_another_sample_rate_fails(self):
        self.manifest["sounds"].clear()
        self.add("door-open.wav", wav(tone(), rate=48000))
        self.assertProblem("16-bit mono PCM at 44100 Hz")

    def test_an_unlevelled_peak_fails(self):
        self.manifest["sounds"].clear()
        self.add("door-open.wav", wav(tone(peak_dbfs=0.0)))
        self.assertProblem("expected -1.0 dBFS")

    def test_a_git_lfs_pointer_is_named(self):
        pointer = b"version https://git-lfs.github.com/spec/v1\noid sha256:" + b"2" * 64 + b"\nsize 1\n"
        self.manifest["sounds"].clear()
        self.add("door-open.wav", pointer)
        self.assertProblem("Git LFS pointer")

    def test_a_truncated_file_fails(self):
        data = wav(tone())
        self.manifest["sounds"].clear()
        self.add("door-open.wav", data[:-10])
        self.assertProblem("RIFF size does not match")

    def test_a_cc_by_source_needs_its_credit_in_credits(self):
        source = self.manifest["sources"]["pack"]
        source["licence"] = "CC-BY-4.0"
        self.assertProblem("needs a credit line")
        source["credit"] = "Door by Someone, CC BY 4.0"
        self.assertProblem("missing from sounds/CREDITS.md")
        (self.root / "sounds/CREDITS.md").write_text("- Door by Someone, CC BY 4.0\n")
        self.assertEqual(self.problems(), [])

    def test_an_unused_source_fails(self):
        self.manifest["sources"]["spare"] = dict(SOURCE)
        self.assertProblem("source spare: no sound uses it")

    def test_an_unknown_source_fails(self):
        self.manifest["sounds"][0]["source"] = "elsewhere"
        self.assertProblem("unknown source")

    def test_a_badly_named_file_fails(self):
        self.manifest["sounds"].clear()
        self.add("Door Open.wav", wav(tone()))
        self.assertProblem("lowercase letters, digits and hyphens")

    def test_a_duplicate_entry_fails(self):
        self.manifest["sounds"].append(copy.deepcopy(self.manifest["sounds"][0]))
        self.assertProblem("listed more than once")

    def test_missing_provenance_fails(self):
        for key, fragment in (("original", "original (the file's path"), ("original_sha256", "original_sha256"),
                              ("moment", "moment (where")):
            with self.subTest(key=key):
                saved = self.manifest["sounds"][0].pop(key)
                self.assertProblem(fragment)
                self.manifest["sounds"][0][key] = saved
        for key in ("page", "download", "sha256", "retrieved", "author"):
            with self.subTest(key=key):
                saved = self.manifest["sources"]["pack"].pop(key)
                self.assertProblem(f"source pack: {key}")
                self.manifest["sources"]["pack"][key] = saved

    def test_an_insecure_address_fails(self):
        self.manifest["sources"]["pack"]["page"] = "http://example.org/pack"
        self.assertProblem("must be an https:// address")

    def test_null_fields_count_as_missing(self):
        sound = self.manifest["sounds"][0]
        for key, fragment in (("original", "original (the file's path"), ("moment", "moment (where")):
            with self.subTest(key=key):
                saved, sound[key] = sound[key], None
                self.assertProblem(fragment)
                sound[key] = saved
        source = self.manifest["sources"]["pack"]
        source["licence"], source["credit"] = "CC-BY-4.0", None
        self.assertProblem("needs a credit line")

    def test_a_null_file_name_is_reported_without_crashing(self):
        self.manifest["sounds"][0]["file"] = None
        self.assertProblem("(unnamed): file names are lowercase")


class IngestTests(unittest.TestCase):
    def test_a_peak_inside_the_fade_still_lands_on_the_target_level(self):
        temporary = tempfile.TemporaryDirectory(prefix="lauder-ingest-")
        self.addCleanup(temporary.cleanup)
        path = Path(temporary.name) / "late-peak.wav"
        ingest.write(path, array.array("f", [0.1, -0.1] * 500 + [0.9]), -1.0, 0.005)
        _, pcm, _ = validate.read_wav(path.read_bytes())
        self.assertLessEqual(abs(validate.peak_dbfs(pcm) + 1.0), validate.PEAK_TOLERANCE_DB)


if __name__ == "__main__":
    unittest.main(verbosity=1)
