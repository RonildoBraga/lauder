#!/usr/bin/env python3
"""Validate the committed bounded sprite pilot with Python's standard library only."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import alpha_bounds, read

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = "apple/sources/content/sprites"
TOOLS = ["sprites/scripts/" + name for name in ("export.py", "bake.py", "Sample.swift", "png.py", "validate.py")]


def sha(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def relative(value):
    path = PurePosixPath(value)
    if not value or path.is_absolute() or ".." in path.parts or "\\" in value:
        raise ValueError("Expected a safe relative path")
    return value


def inputs(recipe):
    """Exact pixel inputs; app assembly/rule drift is checked semantically in hosted tests."""
    return sorted(set(["sprites/mannequin.json", recipe["blend"], recipe["pose"],
                       "blender/animations/mannequin/original-party.blend",
                       "blender/animations/mannequin/verify.py",
                       "apple/sources/content/MannequinPose.swift"] + TOOLS))


def provenance(recipe):
    """Capture-time context, not a requirement to re-bake after unrelated app edits."""
    return sorted(set([recipe["authoringManifest"], "blender/animations/mannequin/build.py", "blender/animations/mannequin/export.py",
                       "blender/scripts/privacy.py", "LICENSE"] + recipe["runtimeSources"]
                      + recipe["assemblySources"]) - set(inputs(recipe)))


def all_inputs(recipe):
    """All inputs stay frozen during a capture, including historical code context."""
    return sorted(inputs(recipe) + provenance(recipe))


def finite(value):
    if isinstance(value, float) and not math.isfinite(value):
        raise ValueError("Non-finite metadata")
    if isinstance(value, dict):
        for item in value.values(): finite(item)
    if isinstance(value, list):
        for item in value: finite(item)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def validate(root=ROOT, output=None, runtime=True):
    root = Path(root)
    output = Path(output) if output else root / OUTPUT
    recipe = json.loads((root / "sprites/mannequin.json").read_text())
    data = json.loads((output / "mannequin-atlas.json").read_text())
    finite(data)
    require(data["version"] == recipe["version"] == 1, "Unsupported sprite schema")
    require(data["appearance"] == recipe["appearance"], "Appearance mismatch")
    require(data["assembly"] == {"palette": recipe["palette"], "equipment": recipe["equipment"],
                                 "roughness": 0.9, "metallic": 0}, "Capture assembly drift")
    require(set(data["inputs"]) == set(inputs(recipe)), "Input/tool fingerprint coverage mismatch")
    require(set(data["codeProvenance"]) == set(provenance(recipe)), "Code provenance coverage mismatch")
    for path, digest in data["codeProvenance"].items():
        relative(path)
        require(isinstance(digest, str) and len(digest) == 64
                and all(c in "0123456789abcdef" for c in digest), "Invalid provenance digest")
        require((root / path).is_file(), "Missing provenance source: " + path)
    for path, expected in data["inputs"].items():
        file = root / relative(path)
        with file.open("rb") as stream:
            payload = stream.read(128)
        require(not payload.startswith(b"version https://git-lfs.github.com/spec/v1") and payload,
                "Missing source/LFS payload: " + path)
        require(sha(file) == expected, "Input/tool hash drift: " + path)
    require(data["capture"]["sourceBefore"] == data["capture"]["sourceAfter"] == data["inputs"][recipe["blend"]],
            "Saved Blender source changed during capture")
    require(set(data["capture"]["linkedInputs"]) == {"blender/animations/mannequin/original-party.blend"},
            "Missing/unexpected linked library")
    for path, expected in data["capture"]["linkedInputs"].items():
        require(path in data["inputs"] and data["inputs"][path] == expected, "Unknown/changed linked input")
    require(data["capture"]["frameCount"] == len(data["frames"]), "Capture frame count mismatch")
    require(data["capture"]["maximumProjectionErrorPixels"] <= 0.02, "Capture projection registration failed")
    require(data["capture"]["openArtistSceneTouched"] is False, "Artist scene must remain untouched")
    actual = data["capture"]["actualSettings"]
    for key in ("engine", "samples", "viewTransform", "look", "exposure", "gamma", "transparent", "motionBlur",
                "shadows", "displayDevice", "outputColourSpace", "ditherIntensity", "depthOfField", "compositing", "sequencer"):
        require(actual[key] == recipe["render"][key], "Actual render setting mismatch: " + key)
    require(actual["format"] == "PNG" and actual["colourMode"] == "RGBA" and actual["depth"] == "8"
            and actual["pixelAspect"] == [1, 1], "Actual image encoding mismatch")
    for name in ("key", "fill"):
        position = recipe["render"][name]["position"]
        length = math.sqrt(sum(value * value for value in position))
        require(abs(actual[name]["energy"] - recipe["render"][name]["energy"]) < 0.00001
                and max(abs(a + b / length) for a, b in zip(actual[name]["direction"], position)) < 0.00001,
                "Actual fixed world light mismatch")
    require(data["directionsDegrees"] == recipe["directionsDegrees"] == [-135, -90, -45, 0, 45, 90, 135, 180],
            "Heading convention/mirroring mismatch")
    require(data["camera"] == recipe["camera"] and data["render"] == recipe["render"], "Capture settings drift")
    require(data["unsupported"] == recipe["unsupported"], "Unsupported-state declaration drift")
    require(data["canvasGrouping"] == recipe["canvasGrouping"], "Canvas grouping contract drift")
    require(data["coordinates"] == recipe["coordinates"], "Coordinate basis drift")
    require(data["coordinates"]["sourceToRuntime"] == [[-1, 0, 0], [0, 0, 1], [0, 1, 0]], "Source conversion mismatch")
    require(data["alpha"] == recipe["alpha"] and data["mipmaps"] is False, "Alpha/mip contract mismatch")
    tier = data["tier"]
    require(tier in (recipe["runtimeTier"], recipe["comparisonTier"]), "Unsupported reference tier")
    require(not runtime or tier == recipe["runtimeTier"], "Only the approved low tier is a runtime candidate")
    expected_scale = tier / (recipe["camera"]["referenceHeightMetres"] * math.cos(math.radians(35)))
    require(abs(data["pixelsPerMetre"] - expected_scale) < 0.000001, "World scale mismatch")
    require(data["maximumNormalisedRootXZ"] <= 0.000001, "Horizontal root travel remains in capture")
    require(data["maximumRightGripGap"] <= 0.002, "Unreachable baked weapon grip")
    require(data["minimumFootCornerY"] >= -0.00001, "Foot geometry below ground")
    require(data["measuredResidentBytes"] is None, "P1 does not measure GPU residency")

    pages = []
    byte_count = 0
    for index, page in enumerate(data["pages"]):
        require(page["file"] == f"mannequin-atlas-{index}.png", "Unexpected canonical page name")
        path = output / relative(page["file"])
        require(path.stat().st_size <= 64 * 1024 * 1024, "Oversized PNG payload")
        require(sha(path) == page["sha256"], "Page hash drift")
        width, height, pixels = read(path, recipe["maximumPageDimension"])
        require(page["size"] == [width, height], "Page dimensions mismatch")
        byte_count += width * height * 4
        pages.append((width, height, pixels))
    require(pages and data["rgba8BaseBytes"] == byte_count, "Allocated page byte count mismatch")
    require(not runtime or byte_count <= recipe["maximumRuntimeRGBABytes"], "Runtime page allocation budget exceeded")
    require(data["possibleDecodedCPUBytes"] == byte_count, "Decoded-copy arithmetic mismatch")
    expected_files = {"mannequin-atlas.json"} | {page["file"] for page in data["pages"]}
    require({path.name for path in output.iterdir() if path.is_file()} == expected_files, "Unexpected/missing generated output")

    poses = json.loads((root / recipe["pose"]).read_text())
    specs = {clip["name"]: clip for clip in recipe["clips"]}
    require(set(data["clips"]) == set(specs), "Clip scope mismatch")
    expected_frames = set()
    for name, spec in specs.items():
        clip = data["clips"][name]
        count = 13 if spec["mode"] == "action" else spec["samples"]
        require(clip["samples"] == count and clip["loop"] == (spec["mode"] == "cycle"), "Clip sample/loop mismatch")
        require(clip["duration"] == poses["clips"][name]["duration"]
                and clip["nominalSpeed"] == poses["clips"][name]["nominalSpeed"], "Authored duration/speed mismatch")
        require(len(clip["canvases"]) == 8, "Missing heading canvas")
        for canvas in clip["canvases"]:
            require(len(canvas["size"]) == len(canvas["pivot"]) == 2
                    and all(type(n) is int and n > 0 for n in canvas["size"]), "Invalid canvas")
            require(all(0 <= p <= size for p, size in zip(canvas["pivot"], canvas["size"])), "Pivot outside fixed canvas")
        if spec["mode"] == "action":
            require(set(clip["phases"]) == {"windup", "active", "recovery"}, "Missing action phase")
            for phase_index, phase in enumerate(("windup", "active", "recovery")):
                require(clip["phases"][phase] == [{"progress": i / 4, "sample": phase_index * 4 + i} for i in range(5)],
                        "Phase endpoints/aliases must include zero and one")
        for direction in range(8):
            for sample in range(count):
                expected_frames.add(f"{name}.d{direction}.s{sample}")
    require({frame["id"] for frame in data["frames"]} == expected_frames and len(data["frames"]) == len(expected_frames),
            "Duplicate/missing directional frames")
    rectangles = [[] for _ in pages]
    required_markers = {"ground", "root", "footL", "footR", "handL", "handR", "rightGrip", "hilt", "bladeTip", "shieldGrip"}
    for frame in data["frames"]:
        clip = data["clips"][frame["clip"]]
        canvas = clip["canvases"][frame["direction"]]
        require(frame["id"] == f"{frame['clip']}.d{frame['direction']}.s{frame['sample']}", "Frame identity mismatch")
        require(frame["yawDegrees"] == data["directionsDegrees"][frame["direction"]], "Frame yaw mismatch")
        require(type(frame["page"]) is int and 0 <= frame["page"] < len(pages), "Invalid page index")
        width, height, pixels = pages[frame["page"]]
        rect = frame["rect"]
        require(len(rect) == 4 and all(type(n) is int for n in rect), "Non-integer rectangle")
        x, y, w, h = rect
        require(x >= 0 and y >= 0 and w > 0 and h > 0 and x + w <= width and y + h <= height, "Rectangle outside page")
        require([w, h] == canvas["size"] and frame["pivot"] == canvas["pivot"], "Unstable per-clip canvas/pivot")
        for a, b, c, d in rectangles[frame["page"]]:
            require(x + w <= a or a + c <= x or y + h <= b or b + d <= y, "Overlapping frame rectangles")
        rectangles[frame["page"]].append(rect)
        bounds = alpha_bounds(width, height, pixels, rect)
        require(bounds is not None and bounds == frame["alphaBounds"], "Empty or changed alpha silhouette")
        require(bounds[0] >= 2 and bounds[1] >= 2 and bounds[2] <= w - 2 and bounds[3] <= h - 2, "Visible pixels touch canvas/gutter")
        require(set(frame["landmarks"]) == required_markers, "Missing registration/contact landmark")
        require(frame["landmarks"]["ground"] == [0, 0, 0], "Ground origin moved")
        require(set(frame["projectedLandmarks"]) == required_markers, "Missing projected landmark")
        if frame["clip"] == "run":
            require(abs(frame["cycle"] - frame["sample"] / 12) < 0.000001 and 0 <= frame["cycle"] < 1, "Invalid loop sample")
        require(all(len(point) == 3 for point in frame["landmarks"].values()), "Invalid world landmark")
        require(all(len(point) == 2 for point in frame["projectedLandmarks"].values()), "Invalid pixel landmark")
        pitch, yaw = [math.radians(recipe["camera"][key]) for key in ("pitchDegrees", "yawDegrees")]
        right = math.cos(yaw), 0, -math.sin(yaw)
        up = -math.sin(yaw) * math.sin(pitch), math.cos(pitch), -math.cos(yaw) * math.sin(pitch)
        for name, point in frame["landmarks"].items():
            expected = [canvas["pivot"][0] + sum(a * b for a, b in zip(right, point)) * expected_scale,
                        canvas["pivot"][1] - sum(a * b for a, b in zip(up, point)) * expected_scale]
            require(max(abs(a - b) for a, b in zip(expected, frame["projectedLandmarks"][name])) <= 0.02,
                    "Landmark camera/pivot projection drift")
        root_point = frame["landmarks"]["root"]
        require(abs(root_point[0]) <= 0.000001 and abs(root_point[2]) <= 0.000001, "Frame ROOT horizontal travel remains")
        if frame["clip"] == "slash":
            index = frame["sample"]
            phase_index = 0 if index <= 4 else 1 if index <= 8 else 2
            phase = ("windup", "active", "recovery")[phase_index]
            progress = (index - phase_index * 4) / 4
            markers = poses["clips"]["slash"]["phases"]
            start = markers[phase]
            end = markers[("active", "recovery", "end")[phase_index]]
            require(frame["phase"] == phase and abs(frame["phaseProgress"] - progress) <= 0.000001,
                    "Frame action phase/progress mismatch")
            require(abs(frame["poseTime"] - (start + (end - start) * progress)) <= 0.000001,
                    "Frame authored phase time mismatch")
        elif frame["clip"] == "run":
            require(abs(frame["poseTime"] - frame["cycle"] * clip["duration"]) <= 0.000001,
                    "Frame locomotion time mismatch")
        else:
            require(frame["poseTime"] == 0, "Still pose time mismatch")
    return {"frames": len(data["frames"]), "pages": len(pages), "rgba8BaseBytes": byte_count,
            "maximumCaptureProjectionErrorPixels": data["capture"]["maximumProjectionErrorPixels"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--comparison", action="store_true")
    args = parser.parse_args()
    print(json.dumps(validate(output=args.output, runtime=not args.comparison), sort_keys=True))


if __name__ == "__main__":
    main()
