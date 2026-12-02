#!/usr/bin/env python3
"""Portable validation for the bounded, opaque house-face atlas; no Blender required."""
import argparse
import hashlib
import json
import math
import struct
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "blender"))
from lighting.profile import PROFILE_TOOL, WORLD_SOURCE, resolve_recipe, validate_capture_lights
sys.path.insert(0, str(ROOT / "sprites/scripts"))
from png import read

OUTPUT = ROOT / "apple/sources/content/environment"
PAGE = "house-pilot-atlas.png"
MANIFEST = "house-pilot-atlas.json"
GEOMETRY = "house-pilot-geometry.json"
PADDING = 4
DENSITY = 40
BUDGET = 8 * 1024 * 1024
MAXIMUM = 2048
FACE_ORDER = ["+X", "-X", "+Y", "-Y", "+Z", "-Z"]
# Outward normal, horizontal image axis, vertical image axis in box-local runtime space.
FACES = [([1, 0, 0], [0, 0, -1], [0, 1, 0]),
         ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
         ([0, 1, 0], [1, 0, 0], [0, 0, -1]),
         ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
         ([0, 0, 1], [1, 0, 0], [0, 1, 0]),
         ([0, 0, -1], [-1, 0, 0], [0, 1, 0])]
TOOLS = ["blender/environments/house-pilot/" + name for name in ("export.py", "bake.py")] + ["sprites/scripts/png.py"]
TOOLS += [PROFILE_TOOL, WORLD_SOURCE, "sprites/mannequin.json", "blender/environments/house-pilot/validate.py"]


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def canonical(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode()


def layout(value):
    require(isinstance(value, dict) and set(value) == {"version", "boxes"} and value["version"] == 1,
            "Invalid geometry schema")
    boxes = value["boxes"]
    require(isinstance(boxes, list) and boxes, "Empty geometry")
    result = []
    names = set()
    for box in boxes:
        require(isinstance(box, dict) and set(box) == {"id", "size", "position", "rotation", "colour", "kind"},
                "Invalid geometry fields")
        require(isinstance(box["id"], str) and box["id"] and box["id"] not in names,
                "Missing or duplicate box identity")
        names.add(box["id"])
        require(box["kind"] in {"floor", "mark", "wall", "base", "stair", "tread"}, "Unknown surface kind")
        normal = {"id": box["id"], "kind": box["kind"]}
        for key, count in (("size", 3), ("position", 3), ("rotation", 4), ("colour", 3)):
            values = box[key]
            require(isinstance(values, list) and len(values) == count
                    and all(type(v) in (float, int) and math.isfinite(v) for v in values),
                    "Invalid geometry vector: " + key)
            normal[key] = [float(v) for v in values]
        require(all(v > 0 for v in normal["size"]), "Nonpositive box size")
        require(all(0 <= v <= 1 for v in normal["colour"]), "Invalid surface colour")
        require(abs(sum(v * v for v in normal["rotation"]) - 1) < 0.0002, "Nonunit box rotation")
        result.append(normal)
    return {"version": 1, "boxes": sorted(result, key=lambda b: b["id"])}


def face_size(box, face):
    _, across, up = FACES[face]
    # A tiny allowance avoids an extra texel from float32 encodings of exact dimensions.
    return [max(4, math.ceil(sum(abs(a) * b for a, b in zip(axis, box["size"])) * DENSITY - 0.00001))
            for axis in (across, up)]


def recipe():
    shared = resolve_recipe(json.loads((ROOT / "sprites/mannequin.json").read_text()), ROOT)
    render = shared["render"]
    require(render["engine"] == "BLENDER_EEVEE" and render["viewTransform"] == "Standard"
            and render["outputColourSpace"] == "sRGB" and not render["shadows"], "Unsupported shared lighting recipe")
    return {"render": render, "lightingSource": shared["lightingSource"], "density": DENSITY, "minimumFacePixels": 4, "padding": PADDING, "mipmaps": False,
            "maximumDimension": MAXIMUM, "maximumRGBABytes": BUDGET, "faceOrder": FACE_ORDER,
            "faceAxes": [{"normal": n, "across": a, "up": u} for n, a, u in FACES],
            "mode": "isolated analytic box-face orthographic capture", "extendedFacePixels": 2,
            "ambientOcclusion": False,
            "crossObjectShadows": False, "worldSpaceDetail": 1,
            "detail": "deterministic subtle planks/plaster/stone; opaque charts with edge-extruded gutters"}


def validate(output=OUTPUT, geometry=None):
    output = Path(output)
    data = json.loads((output / MANIFEST).read_text())
    require(data["version"] == 1 and data["recipe"] == recipe(), "Recipe/schema drift")
    require(data["inputs"] == {name: sha(ROOT / name) for name in TOOLS}, "Pixel-input/tool hash drift")
    require(data["geometryFile"] == GEOMETRY and sha(output / GEOMETRY) == data["geometrySHA256"],
            "Geometry snapshot hash drift")
    snapshot = layout(json.loads((output / GEOMETRY).read_text()))
    require((output / GEOMETRY).read_bytes() == canonical(snapshot), "Noncanonical geometry snapshot")
    if geometry is not None:
        require(snapshot == layout(json.loads(Path(geometry).read_text())), "Current layout differs from baked geometry")
    require(data["faceOrder"] == FACE_ORDER and data["padding"] == PADDING
            and data["texelsPerMetre"] == DENSITY and data["mipmaps"] is False, "Atlas policy drift")
    page = data["page"]
    require(set(page) == {"file", "width", "height", "sha256"} and page["file"] == PAGE,
            "Invalid page identity")
    require(all(type(page[k]) is int and 0 < page[k] <= MAXIMUM for k in ("width", "height")),
            "Page dimension outside bound")
    allocation = page["width"] * page["height"] * 4
    require(allocation == data["rgba8Bytes"] and allocation <= BUDGET, "Logical texture budget exceeded")
    require(sha(output / PAGE) == page["sha256"], "Page hash drift")
    w, h, pixels = read(output / PAGE)
    require([w, h] == [page["width"], page["height"]], "Decoded page dimensions differ")
    require(len(data["boxes"]) == len(snapshot["boxes"]), "Box membership drift")
    packed = []
    for actual, source in zip(data["boxes"], snapshot["boxes"]):
        require(set(actual) == set(source) | {"faces"} and all(actual[key] == value for key, value in source.items()),
                "Box identity/transform/colour drift")
        require(len(actual["faces"]) == 6, "Missing face")
        for index, face in enumerate(actual["faces"]):
            require(set(face) == {"rect"}, "Unexpected face fields")
            rect = face["rect"]
            require(isinstance(rect, list) and len(rect) == 4 and all(type(n) is int for n in rect),
                    "Noninteger face rectangle")
            x, y, fw, fh = rect
            require([fw, fh] == face_size(source, index), "Face density/scale drift")
            require(x >= PADDING and y >= PADDING and x + fw + PADDING <= w and y + fh + PADDING <= h,
                    "Face/gutter outside atlas")
            outer = [x - PADDING, y - PADDING, fw + 2 * PADDING, fh + 2 * PADDING]
            for ox, oy, ow, oh in packed:
                require(outer[0] + outer[2] <= ox or ox + ow <= outer[0]
                        or outer[1] + outer[3] <= oy or oy + oh <= outer[1], "Overlapping face gutters")
            packed.append(outer)
            for row in range(-PADDING, fh + PADDING):
                for col in range(-PADDING, fw + PADDING):
                    sample = ((y + row) * w + x + col) * 4
                    edge = ((y + min(fh - 1, max(0, row))) * w + x + min(fw - 1, max(0, col))) * 4
                    require(pixels[sample + 3] == 255, "Nonopaque face/gutter")
                    if row < 0 or col < 0 or row >= fh or col >= fw:
                        require(pixels[sample:sample + 4] == pixels[edge:edge + 4], "Gutter is not edge-extruded")
    capture = data["capture"]
    require(capture["engine"] == "BLENDER_EEVEE" and capture["faces"] == len(packed)
            and capture["sourceBefore"] == capture["sourceAfter"]
            and len(capture["sourceBefore"]) == 64
            and 0 <= capture["maximumProjectionErrorPixels"] < 0.02,
            "Capture/source projection proof invalid")
    expected_exposure = struct.unpack(">f", struct.pack(">f", data["recipe"]["render"]["exposure"]))[0]
    require(capture["exposure"] == expected_exposure, "Actual capture exposure mismatch")
    validate_capture_lights(capture["lights"], data["recipe"]["render"])
    require(capture["shadows"] is False and capture["ambientOcclusion"] is False,
            "Unapproved cross-object occlusion")
    return {"boxes": len(snapshot["boxes"]), "faces": len(packed), "page": [w, h],
            "rgba8Bytes": allocation, "gpuResidencyMeasured": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--layout", type=Path)
    args = parser.parse_args()
    print(json.dumps(validate(args.output, args.layout), sort_keys=True))
