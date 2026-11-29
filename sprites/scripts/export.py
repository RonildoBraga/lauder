#!/usr/bin/env python3
"""Bake the bounded mannequin pilot headlessly; validate the complete set before publishing."""
import argparse
import datetime
import itertools
import json
import math
import re
from pathlib import Path
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import alpha_bounds, bleed, read, write
from validate import ROOT, OUTPUT, all_inputs, inputs, provenance, relative, sha, validate

sys.path.insert(0, str(ROOT / "blender/animations/mannequin"))
from verify import add, rot  # Checked existing pose exporter maths; no Blender import.


def project(point, recipe):
    pitch, yaw = [math.radians(recipe["camera"][key]) for key in ("pitchDegrees", "yawDegrees")]
    right = math.cos(yaw), 0, -math.sin(yaw)
    up = -math.sin(yaw) * math.sin(pitch), math.cos(pitch), -math.cos(yaw) * math.sin(pitch)
    return [sum(a * b for a, b in zip(point, axis)) for axis in (right, up)]


def corners(box):
    for signs in itertools.product((-0.5, 0.5), repeat=3):
        yield add(box["position"], rot(box["rotation"], [a * b for a, b in zip(box["size"], signs)]))


def canvases(frames, recipe, ppm):
    result = {}
    padding = recipe["canvasPaddingPixels"]
    for clip in recipe["clips"]:
        for direction in range(8):
            points = [project(corner, recipe) for frame in frames
                      if frame["clip"] == clip["name"] and frame["direction"] == direction
                      for box in frame["boxes"] for corner in corners(box)]
            left = math.floor(min(p[0] for p in points) * ppm) - padding
            right = math.ceil(max(p[0] for p in points) * ppm) + padding
            bottom = math.floor(min(p[1] for p in points) * ppm) - padding
            top = math.ceil(max(p[1] for p in points) * ppm) + padding
            result[f"{clip['name']}.d{direction}"] = {
                "size": [right - left, top - bottom], "pivot": [-left, top],
                "projectedOrigin": [left, top]}
    return result


def layout(frames, canvas, maximum):
    pages, positions = [], {}
    page, x, y, row = 0, 0, 0, 0
    for frame in sorted(frames, key=lambda f: (-canvas[f"{f['clip']}.d{f['direction']}"]["size"][1], f["clip"], f["direction"], f["sample"])):
        width, height = canvas[f"{frame['clip']}.d{frame['direction']}"]["size"]
        if width > maximum or height > maximum:
            raise ValueError("A fixed clip canvas exceeds the bounded page")
        if x + width > maximum:
            x, y, row = 0, y + row, 0
        if y + height > maximum:
            page, x, y, row = page + 1, 0, 0, 0
        while len(pages) <= page:
            pages.append([0, 0])
        positions[frame["id"]] = page, [x, y, width, height]
        pages[page] = [max(pages[page][0], x + width), max(pages[page][1], y + height)]
        x, row = x + width, max(row, height)
    return [[math.ceil(value / 4) * 4 for value in size] for size in pages], positions


def contact_sheet(folder, frames, canvas, background):
    selected = {(f["direction"], f["clip"]): f for f in frames
                if f["sample"] == {"idle": 0, "run": 3, "slash": 6}[f["clip"]]}
    width = max(c["size"][0] for c in canvas.values())
    height = max(c["size"][1] for c in canvas.values())
    sheet_width, sheet_height = width * 3, height * 8
    colour = 255 if background == "white" else 0
    pixels = bytearray([colour, colour, colour, 255] * sheet_width * sheet_height)
    for direction in range(8):
        for column, clip in enumerate(("idle", "run", "slash")):
            frame = selected[direction, clip]
            w, h, image = read(folder / (frame["id"] + ".png"))
            for y in range(h):
                for x in range(w):
                    source = (y * w + x) * 4
                    target = ((direction * height + y) * sheet_width + column * width + x) * 4
                    alpha = image[source + 3] / 255
                    pixels[target:target + 3] = bytes(round(channel * alpha + colour * (1 - alpha)) for channel in image[source:source + 3])
    write(folder / f"comparison-{background}.png", sheet_width, sheet_height, pixels)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", type=Path)
    parser.add_argument("--tier", type=int, choices=(128, 256), default=128)
    parser.add_argument("--output", type=Path, help="fresh private scratch directory")
    parser.add_argument("--sample-only", action="store_true")
    parser.add_argument("--publish", action="store_true", help="validate then copy the128 tier to the canonical resource directory")
    args = parser.parse_args()
    if args.publish and args.tier != 128:
        parser.error("The256 tier is an offline quality comparison, not a runtime payload")
    recipe = json.loads((ROOT / "sprites/mannequin.json").read_text())
    before = {relative(path): sha(ROOT / relative(path)) for path in all_inputs(recipe)}
    subprocess.run([sys.executable, "-I", "-B", str(ROOT / "blender/animations/mannequin/verify.py")], check=True)
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d-%H%M%S")
    folder = (args.output or ROOT / ".local/sprites" / f"{stamp}-{args.tier}").resolve()
    if not folder.is_relative_to((ROOT / ".local/sprites").resolve()):
        raise ValueError("Capture intermediates must stay under the ignored .local/sprites directory")
    if folder.exists():
        raise ValueError("Capture needs a fresh directory to preserve existing evidence")
    folder.mkdir(parents=True)
    binary = folder / "pose-sampler"
    swift_version = subprocess.run(["xcrun", "swiftc", "--version"], check=True, capture_output=True, text=True).stdout.splitlines()[0]
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-O", "-o", str(binary),
                    str(ROOT / "sprites/scripts/Sample.swift"), *[str(ROOT / path) for path in recipe["runtimeSources"]]], check=True)
    pose_file = folder / "resolved-poses.json"
    subprocess.run([str(binary), str(ROOT / "sprites/mannequin.json"), str(ROOT / recipe["pose"]), str(pose_file)], check=True)
    frames = json.loads(pose_file.read_text())
    ppm = args.tier / (recipe["camera"]["referenceHeightMetres"] * math.cos(math.radians(recipe["camera"]["pitchDegrees"])))
    canvas = canvases(frames, recipe, ppm)
    sizes, positions = layout(frames, canvas, recipe["maximumPageDimension"])
    allocation = sum(w * h * 4 for w, h in sizes)
    if args.tier == recipe["runtimeTier"] and allocation > recipe["maximumRuntimeRGBABytes"]:
        raise ValueError(f"Runtime capture gate failed before render: allocated RGBA8 pages need {allocation} bytes")
    job = {"root": str(ROOT), "recipe": recipe, "frames": frames, "canvases": canvas, "pixelsPerMetre": ppm}
    (folder / "job.json").write_text(json.dumps(job, sort_keys=True) + "\n")
    if args.sample_only:
        print(json.dumps({"scratch": str(folder), "frames": len(frames), "canvases": canvas,
                          "pages": sizes, "rgba8BaseBytes": allocation}, sort_keys=True))
        return
    blender = args.blender or shutil.which("blender") or Path("/Applications/Blender.app/Contents/MacOS/Blender")
    with (folder / "blender.log").open("w") as log:
        subprocess.run([str(blender), "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", str(ROOT / "sprites/scripts/bake.py"), "--", str(folder / "job.json")],
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    require_unchanged = before == {path: sha(ROOT / path) for path in all_inputs(recipe)}
    if not require_unchanged:
        raise ValueError("A source/recipe/tool changed during capture; refusing publication")
    staging = folder / "atlas"
    staging.mkdir()
    pages = [bytearray(w * h * 4) for w, h in sizes]
    metadata = []
    foot_y, normalised_root, grip_gap = 0, 0, 0
    for frame in frames:
        width, height, pixels = read(folder / (frame["id"] + ".png"))
        if [width, height] != canvas[f"{frame['clip']}.d{frame['direction']}"]["size"]:
            raise ValueError("Rendered frame dimensions drifted")
        bounds = alpha_bounds(width, height, pixels)
        pixels = bleed(width, height, pixels, recipe["colourBleedPixels"])
        page, rect = positions[frame["id"]]
        x, y, w, h = rect
        page_width = sizes[page][0]
        for row in range(height):
            start = ((y + row) * page_width + x) * 4
            pages[page][start:start + width * 4] = pixels[row * width * 4:(row + 1) * width * 4]
        item = {key: value for key, value in frame.items() if key not in ("boxes", "normalisedRootXZ", "groundLift", "rightGripGap")}
        left, top = canvas[f"{frame['clip']}.d{frame['direction']}"]["projectedOrigin"]
        item.update(page=page, rect=rect, pivot=canvas[f"{frame['clip']}.d{frame['direction']}"]["pivot"], alphaBounds=bounds,
                    projectedLandmarks={name: [project(point, recipe)[0] * ppm - left, top - project(point, recipe)[1] * ppm]
                                        for name, point in frame["landmarks"].items()})
        metadata.append(item)
        normalised_root = max(normalised_root, abs(frame["landmarks"]["root"][0]), abs(frame["landmarks"]["root"][2]))
        grip_gap = max(grip_gap, frame["rightGripGap"])
        foot_y = min(foot_y, *(corner[1] for box in frame["boxes"] if box["name"].startswith("foot.") for corner in corners(box)))
    page_info = []
    for index, ((width, height), pixels) in enumerate(zip(sizes, pages)):
        filename = f"mannequin-atlas-{index}.png"
        write(staging / filename, width, height, pixels)
        page_info.append({"file": filename, "size": [width, height], "sha256": sha(staging / filename)})
    clips = {}
    library = json.loads((ROOT / recipe["pose"]).read_text())
    for spec in recipe["clips"]:
        clip = {"canvases": [{"size": canvas[f"{spec['name']}.d{direction}"]["size"],
                               "pivot": canvas[f"{spec['name']}.d{direction}"]["pivot"]}
                              for direction in range(8)],
                "duration": library["clips"][spec["name"]]["duration"],
                "nominalSpeed": library["clips"][spec["name"]]["nominalSpeed"], "loop": spec["mode"] == "cycle",
                "samples": 13 if spec["mode"] == "action" else spec["samples"]}
        if spec["mode"] == "action":
            clip["phases"] = {phase: [{"progress": i / 4, "sample": p * 4 + i} for i in range(5)]
                              for p, phase in enumerate(("windup", "active", "recovery"))}
        clips[spec["name"]] = clip
    capture = json.loads((folder / "render-record.json").read_text())
    capture["swiftVersion"] = swift_version
    data = {"version": 1, "appearance": recipe["appearance"],
            "inputs": {path: before[path] for path in inputs(recipe)},
            "codeProvenance": {path: before[path] for path in provenance(recipe)}, "pages": page_info,
            "frames": metadata, "clips": clips, "capture": capture, "coordinates": recipe["coordinates"],
            "assembly": {"palette": recipe["palette"], "equipment": recipe["equipment"],
                         "roughness": 0.9, "metallic": 0},
            "camera": recipe["camera"], "render": recipe["render"], "directionsDegrees": recipe["directionsDegrees"],
            "canvasGrouping": recipe["canvasGrouping"],
            "pixelsPerMetre": ppm, "tier": args.tier, "alpha": recipe["alpha"], "mipmaps": False,
            "unsupported": recipe["unsupported"], "maximumNormalisedRootXZ": normalised_root,
            "maximumRightGripGap": grip_gap, "minimumFootCornerY": foot_y,
            "rgba8BaseBytes": allocation, "possibleDecodedCPUBytes": allocation, "measuredResidentBytes": None,
            "licence": "MIT; see LICENSE", "colourMatch": "Initial fixed recipe; actual RealityKit colour/contact/card comparison is P2, not established by capture"}
    (staging / "mannequin-atlas.json").write_text(json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n")
    result = validate(output=staging, runtime=args.tier == recipe["runtimeTier"])
    for background in ("white", "black"):
        contact_sheet(folder, frames, canvas, background)
    if args.publish:
        destination = ROOT / OUTPUT
        destination.mkdir(parents=True, exist_ok=True)
        previous = destination / "mannequin-atlas.json"
        old_pages = json.loads(previous.read_text())["pages"] if previous.exists() else []
        if any(not re.fullmatch(r"mannequin-atlas-[0-9]+\.png", page["file"]) for page in old_pages):
            raise ValueError("Old manifest contains a non-canonical output path; refusing publication")
        if destination.is_symlink() or any((destination / path.name).is_symlink() for path in staging.iterdir()):
            raise ValueError("Generated outputs must not follow symlinks")
        for path in staging.iterdir():
            shutil.copyfile(path, destination / path.name)
        for page in old_pages:
            if page["file"] not in {p["file"] for p in page_info}:
                (destination / page["file"]).unlink()
    print(json.dumps({"scratch": str(folder), "published": args.publish, **result}, sort_keys=True))


if __name__ == "__main__":
    main()
