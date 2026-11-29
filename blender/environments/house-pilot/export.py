#!/usr/bin/env python3
"""Bake actual layout-derived box faces; canonical data is published only after validation."""
import argparse
import datetime
import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate import (ROOT, OUTPUT, PAGE, MANIFEST, GEOMETRY, PADDING, DENSITY, BUDGET,
                      MAXIMUM, FACE_ORDER, TOOLS, canonical, face_size, layout, recipe, sha, validate)
sys.path.insert(0, str(ROOT / "sprites/scripts"))
from png import read, write


def pack(charts):
    """Bounded first-fit shelves; no rotation, sample reduction, image sharing or rescale."""
    candidates = []
    widest = max(c["size"][0] + PADDING * 2 for c in charts)
    widths = sorted({max(widest, w) for w in (256, 512, 768, 1024, 1280, 1536, 1792, MAXIMUM)
                     if max(widest, w) <= MAXIMUM})
    for width in widths:
        shelves, positions = [], {}
        used_w = used_h = 0
        for chart in sorted(charts, key=lambda c: (-c["size"][1], -c["size"][0], c["key"])):
            cw, ch = [n + 2 * PADDING for n in chart["size"]]
            selected = next((s for s in shelves if s["h"] >= ch and s["x"] + cw <= width), None)
            if selected is None:
                selected = {"x": 0, "y": used_h, "h": ch}
                if used_h + ch > MAXIMUM:
                    break
                shelves.append(selected)
                used_h += ch
            positions[chart["key"]] = [selected["x"] + PADDING, selected["y"] + PADDING, *chart["size"]]
            selected["x"] += cw
            used_w = max(used_w, selected["x"])
        if len(positions) == len(charts):
            dimensions = [((n + 3) // 4) * 4 for n in (used_w, used_h)]
            candidates.append((dimensions[0] * dimensions[1], dimensions, positions))
    if not candidates:
        raise ValueError("Face atlas does not fit one bounded page")
    _, dimensions, positions = min(candidates, key=lambda c: (c[0], max(c[1]), c[1]))
    if dimensions[0] * dimensions[1] * 4 > BUDGET:
        raise ValueError("Fixed-scale face atlas exceeds the 8 MiB logical RGBA gate")
    return dimensions, positions


def extrude(page, width, image, rect):
    x, y, w, h = rect
    if len(image) != w * h * 4 or any(image[i] != 255 for i in range(3, len(image), 4)):
        raise ValueError("Face render must be fully opaque and keep its declared dimensions")
    for row in range(-PADDING, h + PADDING):
        sy = min(h - 1, max(0, row))
        for col in range(-PADDING, w + PADDING):
            sx = min(w - 1, max(0, col))
            source = (sy * w + sx) * 4
            target = ((y + row) * width + x + col) * 4
            page[target:target + 4] = image[source:source + 4]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--layout", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="fresh ignored .local scratch folder")
    parser.add_argument("--blender", type=Path, default=Path("/Applications/Blender.app/Contents/MacOS/Blender"))
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    source = layout(json.loads(args.layout.read_text()))
    folder = args.output.resolve()
    if not folder.is_relative_to((ROOT / ".local").resolve()) or folder.exists():
        parser.error("Use a fresh output directory inside this checkout's ignored .local folder")
    folder.mkdir(parents=True)
    settings = recipe()
    before = {name: sha(ROOT / name) for name in TOOLS}
    charts = [{"key": f"{i:03d}-{face}", "box": i, "face": face, "size": face_size(box, face)}
              for i, box in enumerate(source["boxes"]) for face in range(6)]
    dimensions, positions = pack(charts)
    job = {"geometry": source, "recipe": settings, "charts": charts}
    (folder / "job.json").write_bytes(canonical(job))
    with (folder / "blender.log").open("w") as log:
        result = subprocess.run([str(args.blender), "--background", "--factory-startup", "--python-exit-code", "1",
                                 "--python", str(ROOT / "blender/environments/house-pilot/bake.py"),
                                 "--", str(folder / "job.json")], stdout=log, stderr=subprocess.STDOUT)
    if result.returncode:
        raise ValueError("Headless face capture failed; retained private blender.log")
    if before != {name: sha(ROOT / name) for name in TOOLS} or settings != recipe():
        raise ValueError("A pixel input/tool changed during the capture")
    stage = folder / "atlas"
    stage.mkdir()
    (stage / GEOMETRY).write_bytes(canonical(source))
    page = bytearray(dimensions[0] * dimensions[1] * 4)
    boxes = [{**box, "faces": []} for box in source["boxes"]]
    original_pixels_verified = 0
    for chart in charts:
        w, h, pixels = read(folder / (chart["key"] + ".png"))
        if [w, h] != chart["size"]:
            raise ValueError("Rendered face dimensions differ from fixed texel density")
        rect = positions[chart["key"]]
        extrude(page, dimensions[0], pixels, rect)
        # Verify exact packed content independently of the border-copy operation.
        x, y, _, _ = rect
        for row in range(h):
            actual = page[((y + row) * dimensions[0] + x) * 4:((y + row) * dimensions[0] + x + w) * 4]
            if actual != pixels[row * w * 4:(row + 1) * w * 4]:
                raise ValueError("Packing altered a rendered face pixel")
        original_pixels_verified += w * h
        boxes[chart["box"]]["faces"].append({"rect": rect})
    write(stage / PAGE, *dimensions, page)
    capture = json.loads((folder / "render-record.json").read_text())
    capture["contentPixelsUnchanged"] = original_pixels_verified
    metadata = {"version": 1, "page": {"file": PAGE, "width": dimensions[0], "height": dimensions[1],
                "sha256": sha(stage / PAGE)}, "boxes": boxes, "faceOrder": FACE_ORDER,
                "geometryFile": GEOMETRY, "geometrySHA256": sha(stage / GEOMETRY), "recipe": settings,
                "inputs": before, "padding": PADDING, "texelsPerMetre": DENSITY, "mipmaps": False,
                "rgba8Bytes": len(page), "measuredResidentBytes": None, "capture": capture,
                "licence": "MIT; see LICENSE"}
    (stage / MANIFEST).write_bytes(canonical(metadata))
    proof = validate(stage, args.layout)
    if args.publish:
        OUTPUT.mkdir(parents=True, exist_ok=True)
        for name in (PAGE, GEOMETRY, MANIFEST):
            target = OUTPUT / name
            if target.is_symlink() or OUTPUT.is_symlink():
                raise ValueError("Canonical publication must not follow symlinks")
            shutil.copyfile(stage / name, target)
    print(json.dumps({"published": args.publish, "scratch": str(folder), **proof}, sort_keys=True))


if __name__ == "__main__":
    main()
