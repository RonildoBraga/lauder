#!/usr/bin/env python3
"""Portable checks for the bounded, genuinely baked indirect-radiance comparison."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = "blender/lighting/room-comparison/room.blend"
OUTPUT = "apple/sources/content/lighting/room-comparison.json"
TEXTURE = "apple/sources/content/lighting/room-comparison-indirect.rgba16f"
RECEIPT = "blender/lighting/room-comparison/manifest.json"
TOOLS = ["blender/lighting/room-comparison/" + name for name in ("build.py", "shell.py", "bake.py", "validate.py")]
INPUTS = ["sprites/atlas/pilots/candle/candle-pilot-atlas.json"]
IMAGE_MANIFESTS = ["sprites/atlas/mannequin-atlas.json", "sprites/atlas/enemies/sentry/sentry-atlas.json",
                   "sprites/atlas/environment/house/house-sprites.json", *INPUTS]
SIZE = 512
BYTE_COUNT = SIZE * SIZE * 8
MAXIMUM_BASE_BYTES = 112 * 1024 * 1024


def require(condition, message):
    if not condition:
        raise ValueError("Room comparison: " + message)


def finite(value):
    return type(value) in (int, float) and math.isfinite(value)


def vector(value, length=3):
    return isinstance(value, list) and len(value) == length and all(finite(v) for v in value)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def sha(path):
    return digest(Path(path).read_bytes())


def canonical(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode()


def fields(value, expected, name):
    require(isinstance(value, dict) and set(value) == set(expected.split()), "invalid " + name + " fields")


def pixels(data):
    require(len(data) == BYTE_COUNT, "incorrect RGBA16F byte count")
    minimum, maximum, totals, lit = math.inf, 0.0, [0.0, 0.0, 0.0], 0
    for rgba in struct.iter_unpack("<4e", data):
        require(all(math.isfinite(v) and v >= 0 for v in rgba), "invalid linear pixel")
        require(rgba[3] == 1, "atlas alpha must be opaque")
        minimum = min(minimum, *rgba[:3])
        maximum = max(maximum, *rgba[:3])
        for axis in range(3):
            totals[axis] += rgba[axis]
        lit += max(rgba[:3]) > .00001
    count = SIZE * SIZE
    return {"minimum": minimum, "maximum": maximum,
            "mean": [v / count for v in totals], "nonblackPixels": lit}


def check_uv_overlap(triangles):
    """Reject overlapping atlas interiors at the actual exported texel centres."""
    occupied = bytearray(SIZE * SIZE)
    for a, b, c in triangles:
        denominator = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        require(math.isfinite(denominator) and abs(denominator) > 1e-12, "degenerate UV triangle")
        low_x, high_x = max(0, int(min(a[0], b[0], c[0]) * SIZE)), min(SIZE, math.ceil(max(a[0], b[0], c[0]) * SIZE))
        low_y, high_y = max(0, int(min(a[1], b[1], c[1]) * SIZE)), min(SIZE, math.ceil(max(a[1], b[1], c[1]) * SIZE))
        for y in range(low_y, high_y):
            py = (y + .5) / SIZE
            for x in range(low_x, high_x):
                px = (x + .5) / SIZE
                first = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / denominator
                second = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / denominator
                if min(first, second, 1 - first - second) > 1e-7:
                    index = y * SIZE + x
                    require(not occupied[index], "overlapping global UV interiors")
                    occupied[index] = 1


def allocation(root):
    counts = [json.loads((Path(root) / path).read_text())["rgba8BaseBytes"] for path in IMAGE_MANIFESTS]
    require(all(type(n) is int and n > 0 for n in counts), "invalid existing image allocation")
    total = sum(counts) + BYTE_COUNT
    require(total <= MAXIMUM_BASE_BYTES, "aggregate comparison texture allocation exceeds existing bound")
    return {"existingRGBA8BaseBytes": sum(counts), "indirectRGBA16FBytes": BYTE_COUNT,
            "combinedBaseBytes": total, "maximumBaseBytes": MAXIMUM_BASE_BYTES}


def validate_actor_source(stamp, inputs):
    require(isinstance(stamp, str) and len(stamp) == 64 and stamp == inputs.get(INPUTS[0]),
            "saved reference actor source is stale; rebuild it from the current actor atlas before bake")


def validate(value, data):
    fields(value, "version id camera actor meshes lights indirect", "resource")
    require(type(value["version"]) is int and value["version"] == 1
            and value["id"] == "room-lighting-comparison", "unsupported resource")
    camera = value["camera"]
    fields(camera, "target span pitch yaw nativeExposure", "camera")
    require(vector(camera["target"]) and camera["span"] == 9
            and camera["pitch"] == 35 and camera["yaw"] == 45
            and finite(camera["nativeExposure"]) and 0 <= camera["nativeExposure"] <= 4,
            "invalid comparison camera")
    actor = value["actor"]
    fields(actor, "position direction", "actor")
    require(vector(actor["position"]) and type(actor["direction"]) is int
            and 0 <= actor["direction"] < 8, "invalid actor placement")
    meshes = value["meshes"]
    require(isinstance(meshes, list) and 1 <= len(meshes) <= 64, "invalid room mesh count")
    identities = set()
    triangles = 0
    uv_triangles = []
    for mesh in meshes:
        fields(mesh, "id positions normals uvs indices colour roughness metallic visible", "mesh")
        identity = mesh["id"]
        require(isinstance(identity, str) and identity and identity not in identities, "duplicate/invalid mesh identity")
        identities.add(identity)
        positions, normals, uvs, indices = (mesh[k] for k in ("positions", "normals", "uvs", "indices"))
        require(isinstance(positions, list) and 3 <= len(positions) <= 65536
                and all(vector(p) for p in positions), "invalid mesh positions")
        require(isinstance(normals, list) and len(normals) == len(positions)
                and all(vector(n) and abs(sum(v * v for v in n) - 1) < .001 for n in normals), "invalid mesh normals")
        require(isinstance(uvs, list) and len(uvs) == len(positions)
                and all(vector(uv, 2) and all(0 <= v <= 1 for v in uv) for uv in uvs), "invalid atlas coordinates")
        require(isinstance(indices, list) and len(indices) >= 3 and len(indices) % 3 == 0
                and all(type(i) is int and 0 <= i < len(positions) for i in indices), "invalid triangle indices")
        for start in range(0, len(indices), 3):
            a, b, c = (uvs[indices[start + i]] for i in range(3))
            require(abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) > 1e-12,
                    "degenerate UV triangle")
            uv_triangles.append((a, b, c))
        triangles += len(indices) // 3
        require(vector(mesh["colour"]) and all(0 <= v <= 1 for v in mesh["colour"])
                and all(finite(mesh[k]) and 0 <= mesh[k] <= 1 for k in ("roughness", "metallic"))
                and type(mesh["visible"]) is bool, "invalid mesh material/visibility")
    require(triangles <= 20000 and any(mesh["visible"] for mesh in meshes), "invalid comparison complexity")
    check_uv_overlap(uv_triangles)
    lights = value["lights"]
    require(isinstance(lights, list) and 1 <= len(lights) <= 2, "invalid source lights")
    identities = set()
    for lamp in lights:
        fields(lamp, "id type position target colour intensity radius innerAngleDegrees outerAngleDegrees blenderEnergyWatts shadow", "light")
        require(isinstance(lamp["id"], str) and lamp["id"] and lamp["id"] not in identities, "invalid light identity")
        identities.add(lamp["id"])
        require(lamp["type"] == "spot" and vector(lamp["position"]) and vector(lamp["target"])
                and sum((a - b) ** 2 for a, b in zip(lamp["position"], lamp["target"])) > .001,
                "invalid spot placement")
        require(vector(lamp["colour"]) and all(0 <= v <= 1 for v in lamp["colour"]), "invalid light colour")
        require(all(finite(lamp[k]) and lamp[k] > 0 for k in ("intensity", "radius", "blenderEnergyWatts"))
                and 1 <= lamp["intensity"] <= 40000 and .1 <= lamp["radius"] <= 15
                and finite(lamp["innerAngleDegrees"]) and finite(lamp["outerAngleDegrees"])
                and 0 <= lamp["innerAngleDegrees"] < lamp["outerAngleDegrees"] <= 170, "invalid spot intensity/falloff")
        fields(lamp["shadow"], "enabled lightSize", "shadow")
        require(type(lamp["shadow"]["enabled"]) is bool and finite(lamp["shadow"]["lightSize"])
                and 0 <= lamp["shadow"]["lightSize"] <= .5, "invalid source shadow")
    require(sum(lamp["shadow"]["enabled"] for lamp in lights) <= 2, "too many shadowed lights")
    texture = value["indirect"]
    expected = {"file": Path(TEXTURE).name, "size": [SIZE, SIZE], "format": "rgba16Float",
                "origin": "top-left", "uvOrigin": "bottom-left", "colourSpace": "scene-linear",
                "radianceBakedColorIncluded": True, "bytes": BYTE_COUNT, "sha256": digest(data)}
    require(texture == expected, "invalid or stale indirect texture declaration")
    statistics = pixels(data)
    require(statistics["nonblackPixels"] > 100 and statistics["maximum"] > .0001, "indirect positive control is black")
    return statistics


def verify(root=ROOT, directory=None):
    root = Path(root)
    directory = Path(directory) if directory else None
    resource = directory / Path(OUTPUT).name if directory else root / OUTPUT
    atlas = directory / Path(TEXTURE).name if directory else root / TEXTURE
    receipt = directory / Path(RECEIPT).name if directory else root / RECEIPT
    value = json.loads(resource.read_text())
    data = atlas.read_bytes()
    statistics = validate(value, data)
    record = json.loads(receipt.read_text())
    fields(record, "version source sourceSHA256 sourceUnchanged tools inputs outputs allocation bake controls", "receipt")
    require(record["version"] == 1 and record["source"] == SOURCE and record["sourceUnchanged"] is True
            and record["sourceSHA256"] == sha(root / SOURCE)
            and record["tools"] == {name: sha(root / name) for name in TOOLS}
            and record["inputs"] == {name: sha(root / name) for name in INPUTS}, "stale source/producer receipt")
    require(record["outputs"] == {OUTPUT: sha(resource), TEXTURE: sha(atlas)}, "stale output receipt")
    require(record["allocation"] == allocation(root), "stale aggregate texture allocation")
    bake = record["bake"]
    fields(bake, "engine version type direct indirect colour diffuseBounces maxBounces samples adaptiveSampling margin actorsExcludedFromBake sceneLinearPixels imageColourSpace", "bake")
    require(bake["engine"] == "CYCLES" and isinstance(bake["version"], str) and bake["type"] == "DIFFUSE"
            and bake["direct"] is False and bake["indirect"] is True and bake["colour"] is True
            and type(bake["diffuseBounces"]) is int and bake["diffuseBounces"] >= 2
            and type(bake["maxBounces"]) is int and bake["maxBounces"] >= bake["diffuseBounces"]
            and type(bake["samples"]) is int and bake["samples"] >= 16
            and bake["adaptiveSampling"] is False
            and bake["margin"] == 4 and bake["actorsExcludedFromBake"] is True
            and bake["sceneLinearPixels"] is True and bake["imageColourSpace"] == "Linear Rec.709",
            "unsupported actual bake settings")
    controls = record["controls"]
    fields(controls, "indirect zeroBounce zeroBounceSettings maximumDifference", "GI controls")
    require(controls["indirect"] == statistics and isinstance(controls["zeroBounce"], dict)
            and controls["zeroBounce"].get("maximum", 1) <= .00001
            and controls["zeroBounceSettings"] == {"diffuseBounces": 0, "maxBounces": 0,
                                                   "direct": False, "indirect": True, "colour": True}
            and finite(controls["maximumDifference"]) and controls["maximumDifference"] > .0001,
            "indirect/zero-bounce controls failed")
    return value, record


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path, help="fresh bake output instead of published assets")
    args = parser.parse_args()
    value, record = verify(directory=args.directory)
    print("Room comparison: source, geometry, linear HDR atlas and GI controls verified")
