#!/usr/bin/env python3
"""Capture sixteen neutral idle headings for the bounded room-lighting proof."""
import argparse
import copy
import json
import math
from pathlib import Path
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from candle_atlas import ROOT, OUTPUT, MANIFEST, MODE, MAXIMUM, inputs, recipes, require, validate
from export import canvases, crop_bounds, crop_pixels, layout, project
from png import alpha_bounds, bleed, read, write
from validate import sha


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="fresh ignored .local capture directory")
    parser.add_argument("--blender", type=Path, default=Path("/Applications/Blender.app/Contents/MacOS/Blender"))
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    folder = args.output.resolve()
    require(folder.is_relative_to((ROOT / ".local").resolve()) and not folder.exists(), "use a fresh private output folder")
    folder.mkdir(parents=True)
    before = {name: sha(ROOT / name) for name in inputs()}
    ppm = 128 / (1.85 * math.cos(math.radians(35)))
    source_recipes = recipes()
    actors, captures, sources, packing, sizes = {}, {}, {}, [], {}
    for actor, original in source_recipes.items():
        recipe = copy.deepcopy(original)
        recipe["clips"] = [{"name": "idle", "mode": "still", "samples": 1}]
        output = folder / actor
        output.mkdir()
        recipe_path = output / "recipe.json"
        recipe_path.write_text(json.dumps(recipe, sort_keys=True) + "\n")
        binary = output / "pose-sampler"
        subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-O", "-o", str(binary),
                        str(ROOT / "sprites/scripts/Sample.swift"), *[str(ROOT / p) for p in recipe["runtimeSources"]]], check=True)
        pose_path = output / "poses.json"
        subprocess.run([str(binary), str(recipe_path), str(ROOT / recipe["pose"]), str(pose_path)], check=True)
        frames = json.loads(pose_path.read_text())
        require(len(frames) == 8, "sampler changed proof scope")
        canvas = canvases(frames, recipe, ppm)
        job = {"root": str(ROOT), "recipe": recipe, "frames": frames, "canvases": canvas,
               "pixelsPerMetre": ppm, "captureMode": "albedo"}
        job_path = output / "job.json"
        job_path.write_text(json.dumps(job, sort_keys=True) + "\n")
        with (output / "blender.log").open("w") as stream:
            subprocess.run([str(args.blender), "--background", "--factory-startup", "--python-exit-code", "1",
                            "--python", str(ROOT / "sprites/scripts/bake.py"), "--", str(job_path)],
                           stdout=stream, stderr=subprocess.STDOUT, check=True)
        captures[actor] = json.loads((output / "render-record.json").read_text())
        actors[actor] = []
        for frame in frames:
            width, height, pixels = read(output / (frame["id"] + ".png"))
            source_canvas = canvas[f"idle.d{frame['direction']}"]
            require([width, height] == source_canvas["size"], "capture resized a source canvas")
            bounds = alpha_bounds(width, height, pixels)
            require(bounds is not None, "empty neutral capture")
            crop = crop_bounds(bounds, [width, height], 1)
            expanded = bleed(width, height, pixels, 2)
            image = crop_pixels(expanded, width, crop)
            key = actor + "." + frame["id"]
            sources[key] = image
            item = {k: v for k, v in frame.items() if k not in ("normalisedRootXZ", "groundLift", "rightGripGap")}
            left, top = source_canvas["projectedOrigin"]
            item.update(crop=crop, sourceSize=[width, height], pivot=[source_canvas["pivot"][i] - crop[i] for i in range(2)],
                        alphaBounds=alpha_bounds(crop[2], crop[3], image),
                        projectedLandmarks={name: [project(point, recipe)[0] * ppm - left - crop[0],
                                                  top - project(point, recipe)[1] * ppm - crop[1]]
                                            for name, point in frame["landmarks"].items()})
            actors[actor].append(item)
            packing.append({"id": key, "clip": actor + ".idle", "direction": frame["direction"], "sample": 0})
            sizes[key] = crop[2:]
    require(before == {name: sha(ROOT / name) for name in inputs()}, "source/producer changed during capture")
    dimensions, placements = layout(packing, sizes, 2048)
    require(len(dimensions) == 1 and dimensions[0][0] * dimensions[0][1] * 4 <= MAXIMUM, "proof exceeds its single-page bound")
    width, height = dimensions[0]
    page = bytearray(width * height * 4)
    for actor, frames in actors.items():
        for frame in frames:
            key = actor + "." + frame["id"]
            index, rect = placements[key]
            frame.update(page=index, rect=rect)
            x, y, w, h = rect
            for row in range(h):
                start = ((y + row) * width + x) * 4
                page[start:start + w * 4] = sources[key][row * w * 4:(row + 1) * w * 4]
    staging = folder / "atlas"
    staging.mkdir()
    name = "candle-pilot-atlas-0.png"
    write(staging / name, width, height, page)
    data = {"version": 1, "mode": MODE, "camera": {"pitchDegrees": 35, "yawDegrees": 45},
            "pixelsPerMetre": ppm, "pages": [{"file": name, "size": [width, height], "sha256": sha(staging / name)}],
            "actors": actors, "rgba8BaseBytes": width * height * 4, "inputs": before, "capture": captures}
    (staging / MANIFEST).write_text(json.dumps(data, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n")
    proof = validate(output=staging)
    if args.publish:
        destination = ROOT / OUTPUT
        require(not destination.is_symlink() and destination.resolve() == ROOT.resolve() / OUTPUT,
                "canonical destination cannot be aliased")
        destination.mkdir(parents=True, exist_ok=True)
        require({p.name for p in destination.iterdir()} <= {MANIFEST, name}
                and all(p.is_file() and not p.is_symlink() and p.stat().st_nlink == 1 for p in destination.iterdir()),
                "refuse unrelated or aliased canonical files")
        for path in staging.iterdir():
            shutil.copyfile(path, destination / path.name)
        validate()
    print(json.dumps({**proof, "published": args.publish}, sort_keys=True))


if __name__ == "__main__":
    main()
