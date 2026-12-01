#!/usr/bin/env python3
"""Run house-authoring regressions on an owned scratch copy, never the artist document."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = ROOT / "blender/levels/house/house.blend"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE,
                        help="Copy this candidate source into an owned scratch directory")
    supplied = parser.parse_args().source.resolve()
    (ROOT / ".local").mkdir(exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="house-shell-tests-", dir=ROOT / ".local"))
    before = digest(SOURCE)
    supplied_before = digest(supplied)
    source = folder / "house.blend"
    shutil.copyfile(supplied, source)
    baseline = folder / "baseline.json"
    shutil.copyfile(ROOT / "apple/sources/content/house-level.json", baseline)
    for name in ("ui", "blender"):
        command = ["/Applications/Blender.app/Contents/MacOS/Blender", "--background", "--factory-startup",
                   "--python-exit-code", "1", "--python", str(HERE / ("test-shell-" + name + ".py")),
                   "--", str(source), str(baseline), str(folder)]
        log_path = folder / (name + ".log")
        with log_path.open("w") as log:
            process = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
        if digest(SOURCE) != before:
            raise SystemExit("House-shell tests changed the canonical source")
        if digest(supplied) != supplied_before:
            raise SystemExit("House-shell tests changed the supplied candidate source")
        if process.returncode:
            raise SystemExit("House-shell regression failed; inspect " + str(log_path))
    proof = json.loads((folder / "proof.json").read_text())
    ui_proof = json.loads((folder / "ui-proof.json").read_text())
    if not proof["passed"] or not proof["canonicalSourceUnchanged"] or not ui_proof["passed"]:
        raise SystemExit("House-shell regression produced invalid evidence")
    print(json.dumps({**proof, "coldSessionUI": True, "scratch": str(folder)}, sort_keys=True))


if __name__ == "__main__":
    main()
