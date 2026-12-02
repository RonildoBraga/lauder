#!/usr/bin/env python3
"""Bake the bounded mannequin pilot headlessly; validate the complete set before publishing."""
import argparse
import datetime
import hashlib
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
from validate import ROOT, FAMILIES, family, all_inputs, inputs, provenance, relative, sha, validate, validate_recipe
from lighting.profile import resolve_recipe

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


def shelves(frames, canvas, maximum):
    pages, positions = [], {}
    # First-fit shelves reuse transparent-margin space left in earlier rows and pages.
    # Heights descend, so an existing shelf never grows or shifts a placed frame.
    ordered = sorted(frames, key=lambda f: (-canvas[f["id"]][1], f["clip"], f["direction"], f["sample"]))
    for frame in ordered:
        width, height = canvas[frame["id"]]
        if not (0 < width <= maximum and 0 < height <= maximum):
            raise ValueError("A fixed-scale packed frame exceeds the bounded page")
        placement = None
        for index, page in enumerate(pages):
            for shelf in page["shelves"]:
                if height <= shelf["height"] and shelf["x"] + width <= maximum:
                    placement = index, shelf["x"], shelf["y"]
                    shelf["x"] += width
                    break
            if placement is None and page["height"] + height <= maximum:
                placement = index, 0, page["height"]
                page["shelves"].append({"x": width, "y": page["height"], "height": height})
                page["height"] += height
            if placement is not None:
                break
        if placement is None:
            placement = len(pages), 0, 0
            pages.append({"width": 0, "height": height,
                          "shelves": [{"x": width, "y": 0, "height": height}]})
        index, x, y = placement
        pages[index]["width"] = max(pages[index]["width"], x + width)
        positions[frame["id"]] = index, [x, y, width, height]
    sizes = [[math.ceil(page[key] / 4) * 4 for key in ("width", "height")] for page in pages]
    return sizes, positions


def rectangles(frames, canvas, maximum):
    """Deterministic, non-rotating best-short-side placement into free rectangles."""
    pages, positions = [], {}
    ordered = sorted(frames, key=lambda f: (-max(canvas[f['id']]),
                     -math.prod(canvas[f['id']]), f['id']))
    for frame in ordered:
        width, height = canvas[frame['id']]
        if not (0 < width <= maximum and 0 < height <= maximum):
            raise ValueError("A fixed-scale packed frame exceeds the bounded page")
        choices = [(min(w-width, h-height), max(w-width, h-height), i, y, x)
                   for i, page in enumerate(pages) for x, y, w, h in page['free']
                   if width <= w and height <= h]
        if choices:
            _, _, index, y, x = min(choices)
        else:
            index, x, y = len(pages), 0, 0
            pages.append({'width': 0, 'height': 0, 'free': [(0, 0, maximum, maximum)]})
        page = pages[index]
        remaining = []
        for a, b, w, h in page['free']:
            if x >= a+w or x+width <= a or y >= b+h or y+height <= b:
                remaining.append((a, b, w, h))
                continue
            if x > a: remaining.append((a, b, x-a, h))
            if x+width < a+w: remaining.append((x+width, b, a+w-x-width, h))
            if y > b: remaining.append((a, b, w, y-b))
            if y+height < b+h: remaining.append((a, y+height, w, b+h-y-height))
        remaining = sorted(set(remaining))
        page['free'] = [r for r in remaining if not any(
            q != r and q[0] <= r[0] and q[1] <= r[1]
            and q[0]+q[2] >= r[0]+r[2] and q[1]+q[3] >= r[1]+r[3]
            for q in remaining)]
        page['width'], page['height'] = max(page['width'], x+width), max(page['height'], y+height)
        positions[frame['id']] = index, [x, y, width, height]
    return ([[math.ceil(page[key]/4)*4 for key in ('width', 'height')] for page in pages], positions)


def layout(frames, canvas, maximum, max_pages=8):
    # Both retain every pixel, crop and pivot. Select by allocated bytes, never by resizing.
    limits = sorted({maximum} | {n for n in range(1024, maximum+1, 128)
                                if n >= max(max(v) for v in canvas.values())})
    choices = [pack(frames, canvas, limit) for limit in limits for pack in (shelves, rectangles)]
    choices = [result for result in choices if max_pages is None or len(result[0]) <= max_pages]
    if not choices:
        raise ValueError(f"Fixed-scale captures require more than {max_pages} atlas pages")
    return min(choices, key=lambda result: (sum(w*h for w, h in result[0]), len(result[0])))


def identical_pixels(frames, images):
    """Share image payloads only; distinct animation/depth/ownership metadata survives."""
    unique, aliases, seen = [], {}, {}
    for frame in sorted(frames, key=lambda f: f['id']):
        width, height, pixels = images[frame['id']]
        key = width, height, hashlib.sha256(pixels).hexdigest()
        original = seen.get(key)
        if original is None:
            original = frame['id']
            seen[key] = original
            unique.append(frame)
        aliases[frame['id']] = original
    return unique, aliases


def crop_bounds(bounds, size, gutter):
    left, top = max(0, bounds[0] - gutter), max(0, bounds[1] - gutter)
    right, bottom = min(size[0], bounds[2] + gutter), min(size[1], bounds[3] + gutter)
    return [left, top, right - left, bottom - top]


def crop_pixels(pixels, width, rect):
    x, y, w, h = rect
    return bytearray().join(pixels[((y + row) * width + x) * 4:((y + row) * width + x + w) * 4]
                            for row in range(h))


def contact_sheet(folder, frames, canvas, background, recipe):
    clip_names = [spec["name"] for spec in recipe["clips"]]
    representative = {spec["name"]: (0 if spec["mode"] == "still" else
                      (3 * (spec["samplesPerPhase"] - 1) + 1) // 2 if spec["mode"] == "action"
                      else spec["samples"] // 4) for spec in recipe["clips"]}
    selected = {(f["direction"], f["clip"]): f for f in frames
                if f["sample"] == representative[f["clip"]]}
    width = max(c["size"][0] for c in canvas.values())
    height = max(c["size"][1] for c in canvas.values())
    sheet_width, sheet_height = width * len(clip_names), height * 8
    colour = 255 if background == "white" else 0
    pixels = bytearray([colour, colour, colour, 255] * sheet_width * sheet_height)
    for direction in range(8):
        for column, clip in enumerate(clip_names):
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
    parser.add_argument("--actor", choices=tuple(FAMILIES), default="hero")
    parser.add_argument("--blender", type=Path)
    parser.add_argument("--tier", type=int, choices=(128, 256), default=128)
    parser.add_argument("--output", type=Path, help="fresh private scratch directory")
    parser.add_argument("--sample-only", action="store_true")
    parser.add_argument("--publish", action="store_true", help="validate then copy the128 tier to the canonical resource directory")
    args = parser.parse_args()
    if args.publish and args.tier != 128:
        parser.error("The256 tier is an offline quality comparison, not a runtime payload")
    profile = family(args.actor)
    recipe_path = ROOT / profile["recipe"]
    recipe = resolve_recipe(json.loads(recipe_path.read_text()), ROOT)
    validate_recipe(recipe, args.actor)
    before = {relative(path): sha(ROOT / relative(path)) for path in all_inputs(recipe)}
    subprocess.run([sys.executable, "-I", "-B", str(ROOT / "blender/animations/mannequin/verify.py")], check=True)
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d-%H%M%S")
    folder = (args.output or ROOT / ".local/sprites" / f"{stamp}-{args.actor}-{args.tier}").resolve()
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
    subprocess.run([str(binary), str(recipe_path), str(ROOT / recipe["pose"]), str(pose_file)], check=True)
    frames = json.loads(pose_file.read_text())
    ppm = args.tier / (recipe["camera"]["referenceHeightMetres"] * math.cos(math.radians(recipe["camera"]["pitchDegrees"])))
    canvas = canvases(frames, recipe, ppm)
    # Capture uses stable source canvases. Only packing removes transparent margins;
    # changing resolution or fitting a pose to its rectangle is never allowed.
    if any(max(value["size"]) > recipe["maximumPageDimension"] for value in canvas.values()):
        raise ValueError("A source capture canvas exceeds the bounded dimension")
    job = {"root": str(ROOT), "recipe": recipe, "frames": frames, "canvases": canvas, "pixelsPerMetre": ppm}
    (folder / "job.json").write_text(json.dumps(job, sort_keys=True) + "\n")
    if args.sample_only:
        print(json.dumps({"scratch": str(folder), "frames": len(frames), "canvases": canvas,
                          "packing": "not rendered or measured; runtime budget remains enforced after transparent cropping"}, sort_keys=True))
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
    crops, images = {}, {}
    for frame in frames:
        w, h, pixels = read(folder / (frame["id"] + ".png"))
        if [w, h] != canvas[f"{frame['clip']}.d{frame['direction']}"]["size"]:
            raise ValueError("Rendered source canvas drifted")
        bounds = alpha_bounds(w, h, pixels)
        if bounds is None:
            raise ValueError("Empty rendered pose: " + frame["id"])
        crops[frame["id"]] = crop_bounds(bounds, [w, h], recipe["packingGutterPixels"])
        crop = crops[frame["id"]]
        images[frame["id"]] = (*crop[2:], bleed(*crop[2:], crop_pixels(pixels, w, crop), recipe["colourBleedPixels"]))
    unique, aliases = identical_pixels(frames, images)
    sizes, positions = layout(unique, {key: value[2:] for key, value in crops.items()},
                              recipe["maximumPageDimension"],
                              max_pages=8 if args.tier == recipe["runtimeTier"] else None)
    positions = {frame["id"]: positions[aliases[frame["id"]]] for frame in frames}
    allocation = sum(w * h * 4 for w, h in sizes)
    if args.tier == recipe["runtimeTier"] and allocation > recipe["maximumRuntimeRGBABytes"]:
        raise ValueError(f"Runtime gate failed after lossless fixed-scale packing: {allocation} RGBA8 bytes")
    pages = [bytearray(w * h * 4) for w, h in sizes]
    metadata = []
    packing_proof = []
    foot_y, normalised_root, grip_gap = 0, 0, 0
    for frame in frames:
        width, height, pixels = read(folder / (frame["id"] + ".png"))
        if [width, height] != canvas[f"{frame['clip']}.d{frame['direction']}"]["size"]:
            raise ValueError("Rendered frame dimensions drifted")
        crop = crops[frame["id"]]
        original = crop_pixels(pixels, width, crop)
        width, height = crop[2:]
        bounds = alpha_bounds(width, height, original)
        pixels = bleed(width, height, original, recipe["colourBleedPixels"])
        if any(original[i + 3] != pixels[i + 3] or
               (original[i + 3] and original[i:i + 3] != pixels[i:i + 3])
               for i in range(0, len(original), 4)):
            raise ValueError("Packing altered nontransparent source pixels")
        packing_proof.append({"frame": frame["id"], "crop": crop,
                              "sourcePNGHash": sha(folder / (frame["id"] + ".png")),
                              "opaqueRGBAUnchanged": True})
        page, rect = positions[frame["id"]]
        x, y, w, h = rect
        page_width = sizes[page][0]
        for row in range(height):
            start = ((y + row) * page_width + x) * 4
            pages[page][start:start + width * 4] = pixels[row * width * 4:(row + 1) * width * 4]
        item = {key: value for key, value in frame.items() if key not in ("normalisedRootXZ", "groundLift", "rightGripGap")}
        left, top = canvas[f"{frame['clip']}.d{frame['direction']}"]["projectedOrigin"]
        pivot = canvas[f"{frame['clip']}.d{frame['direction']}"]["pivot"]
        item.update(page=page, rect=rect, crop=crop, pivot=[pivot[0] - crop[0], pivot[1] - crop[1]], alphaBounds=bounds,
                    pixelsSHA256=hashlib.sha256(pixels).hexdigest(),
                    projectedLandmarks={name: [project(point, recipe)[0] * ppm - left - crop[0], top - project(point, recipe)[1] * ppm - crop[1]]
                                        for name, point in frame["landmarks"].items()})
        metadata.append(item)
        normalised_root = max(normalised_root, abs(frame["landmarks"]["root"][0]), abs(frame["landmarks"]["root"][2]))
        grip_gap = max(grip_gap, frame["rightGripGap"])
        foot_y = min(foot_y, *(corner[1] for box in frame["boxes"] if box["name"].startswith("foot.") for corner in corners(box)))
    page_info = []
    for index, ((width, height), pixels) in enumerate(zip(sizes, pages)):
        filename = f"{profile['prefix']}-{index}.png"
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
                "samples": 3 * (spec["samplesPerPhase"] - 1) + 1 if spec["mode"] == "action" else spec["samples"]}
        if spec["mode"] == "action":
            steps = spec["samplesPerPhase"] - 1
            clip["phases"] = {phase: [{"progress": i / steps, "sample": p * steps + i} for i in range(steps + 1)]
                              for p, phase in enumerate(("windup", "active", "recovery"))}
        if spec["mode"] == "reaction":
            clip["eventStart"] = library["clips"][spec["name"]]["eventStart"]
        clips[spec["name"]] = clip
    capture = json.loads((folder / "render-record.json").read_text())
    capture["swiftVersion"] = swift_version
    data = {"version": recipe["version"], "appearance": recipe["appearance"],
            "inputs": {path: before[path] for path in inputs(recipe)},
            "codeProvenance": {path: before[path] for path in provenance(recipe)}, "pages": page_info,
            "frames": metadata, "clips": clips, "capture": capture, "coordinates": recipe["coordinates"],
            "assembly": {"palette": recipe["palette"], "equipment": recipe["equipment"],
                         "roughness": 0.9, "metallic": 0},
            "camera": recipe["camera"], "render": recipe["render"], "directionsDegrees": recipe["directionsDegrees"],
            "canvasGrouping": recipe["canvasGrouping"],
            "packingGutterPixels": recipe["packingGutterPixels"],
            "pixelsPerMetre": ppm, "tier": args.tier, "alpha": recipe["alpha"], "mipmaps": False,
            "unsupported": recipe["unsupported"], "maximumNormalisedRootXZ": normalised_root,
            "maximumRightGripGap": grip_gap, "minimumFootCornerY": foot_y,
            "rgba8BaseBytes": allocation, "possibleDecodedCPUBytes": allocation, "measuredResidentBytes": None,
            "licence": "MIT; see LICENSE", "colourMatch": "Initial fixed recipe; actual RealityKit colour/contact/card comparison is P2, not established by capture"}
    (staging / (profile["prefix"] + ".json")).write_text(json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n")
    (folder / "packing-record.json").write_text(json.dumps({"gutterPixels": recipe["packingGutterPixels"],
            "rescaled": False, "frames": packing_proof, "rgba8BaseBytes": allocation}, sort_keys=True))
    result = validate(output=staging, runtime=args.tier == recipe["runtimeTier"], actor=args.actor)
    for background in ("white", "black"):
        contact_sheet(folder, frames, canvas, background, recipe)
    if args.publish:
        destination = ROOT / profile["output"]
        destination.mkdir(parents=True, exist_ok=True)
        previous = destination / (profile["prefix"] + ".json")
        old_pages = json.loads(previous.read_text())["pages"] if previous.exists() else []
        if any(not re.fullmatch(re.escape(profile["prefix"]) + r"-[0-9]+\.png", page["file"]) for page in old_pages):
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
