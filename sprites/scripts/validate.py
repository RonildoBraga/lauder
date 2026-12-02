#!/usr/bin/env python3
"""Validate the committed bounded sprite pilot with Python's standard library only."""
import argparse
import hashlib
import importlib.util
import itertools
import json
import math
import struct
import sys
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import alpha_bounds, read

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "blender"))
from lighting.profile import PROFILE_TOOL, WORLD_SOURCE, resolve_recipe, validate_capture_lights
OUTPUT = "sprites/atlas"
FAMILIES = {
    "hero": {"recipe": "sprites/mannequin.json", "output": OUTPUT, "prefix": "mannequin-atlas",
             "appearance": "mannequin-hero-pilot", "shield": True, "budget": 32 * 1024 * 1024,
             "clips": {"idle": ("still", 1), "run": ("cycle", 12), "slash": ("action", 13),
                       "walk": ("cycle", 12), "guard": ("still", 1), "dodge": ("action", 13)}},
    "sentry": {"recipe": "sprites/sentry.json", "output": "sprites/atlas/enemies/sentry", "prefix": "sentry-atlas",
               "appearance": "mannequin-sentry-pilot", "shield": False, "budget": 64 * 1024 * 1024,
               "clips": {"idle": ("still", 1), "walk": ("cycle", 12), "run": ("cycle", 12),
                         "backward": ("cycle", 12), "strafe_left": ("cycle", 12), "strafe_right": ("cycle", 12),
                         "sweep": ("action", 13), "thrust": ("action", 13), "hit": ("reaction", 5)}},
}


def family(actor):
    if actor not in FAMILIES:
        raise ValueError("Unknown actor family")
    return FAMILIES[actor]


def recipe_actor(recipe):
    actors = [actor for actor, item in FAMILIES.items() if item["appearance"] == recipe.get("appearance")]
    if len(actors) != 1:
        raise ValueError("Unknown actor appearance")
    return actors[0]


def validate_recipe(recipe, actor):
    """Two explicit capture contracts, not an arbitrary clip or budget override."""
    profile = family(actor)
    require(recipe.get("appearance") == profile["appearance"]
            and type(recipe.get("hasShield", True)) is bool
            and recipe.get("hasShield", True) == profile["shield"], "Actor assembly profile mismatch")
    require(recipe["maximumRuntimeRGBABytes"] == profile["budget"], "Actor budget policy changed")
    require(recipe["runtimeTier"] == 128 and recipe["comparisonTier"] == 256
            and recipe["maximumPageDimension"] == 2048, "Actor scale/page policy changed")
    specs = {clip["name"]: clip for clip in recipe["clips"]}
    require(len(specs) == len(recipe["clips"]) and set(specs) == set(profile["clips"]), "Clip scope mismatch")
    for name, (mode, count) in profile["clips"].items():
        spec = specs[name]
        require(spec["mode"] == mode, "Clip sampling mode mismatch")
        samples = 3 * (spec["samplesPerPhase"] - 1) + 1 if mode == "action" else spec["samples"]
        require(samples == count, "Actor sample policy changed")
    if actor == "sentry":
        require(recipe["palette"]["accent"] == [0.64, 0.36, 0.2]
                and recipe["palette"]["limb"] == [0.24, 0.24, 0.24]
                and recipe["equipment"]["bladeSize"] == [0.12, 0.075, 1.7], "Sentry appearance changed")


TOOLS = ["sprites/scripts/" + name for name in ("export.py", "bake.py", "Sample.swift", "png.py", "validate.py")]
TOOLS += [PROFILE_TOOL]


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
    return sorted(set([family(recipe_actor(recipe))["recipe"], recipe["blend"], recipe["pose"],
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


def vector(value, count, message):
    require(isinstance(value, list) and len(value) == count
            and all(type(n) in (int, float) and math.isfinite(n) for n in value), message)


def rotate(quaternion, point):
    """Apply the captured xyzw unit quaternion without introducing a scale/normalisation."""
    q, w = quaternion[:3], quaternion[3]
    def cross(a, b):
        return [a[1] * b[2] - a[2] * b[1],
                a[2] * b[0] - a[0] * b[2],
                a[0] * b[1] - a[1] * b[0]]
    first = cross(q, point)
    second = cross(q, [a + w * p for a, p in zip(first, point)])
    return [p + 2 * delta for p, delta in zip(point, second)]


def multiply(a, b):
    x, y, z, w = a
    i, j, k, r = b
    return [w * i + x * r + y * k - z * j,
            w * j - x * k + y * r + z * i,
            w * k + x * j - y * i + z * r,
            w * r - x * i - y * j - z * k]


def close(a, b, message):
    require(max(abs(x - y) for x, y in zip(a, b)) <= 0.00005, message)


def anchor(box, proxy):
    norm = math.sqrt(sum(n * n for n in proxy["rotation"]))
    inverse = [-n / norm for n in proxy["rotation"][:3]] + [proxy["rotation"][3] / norm]
    bone_rotation = multiply(box["rotation"], inverse)
    offset = rotate(bone_rotation, proxy["position"])
    return [p - delta for p, delta in zip(box["position"], offset)]


def box_corners(box):
    for signs in itertools.product((-0.5, 0.5), repeat=3):
        offset = rotate(box["rotation"], [size * sign for size, sign in zip(box["size"], signs)])
        yield [position + delta for position, delta in zip(box["position"], offset)]


def project(point, camera):
    pitch, yaw = [math.radians(camera[key]) for key in ("pitchDegrees", "yawDegrees")]
    right = math.cos(yaw), 0, -math.sin(yaw)
    up = -math.sin(yaw) * math.sin(pitch), math.cos(pitch), -math.cos(yaw) * math.sin(pitch)
    return [sum(a * b for a, b in zip(point, axis)) for axis in (right, up)]


def expected_boxes(recipe, poses):
    proxies = poses["proxies"]
    require(len(proxies) == 17 and len({p["name"] for p in proxies}) == 17,
            "Expected the checked seventeen-proxy mannequin")
    boxes = {p["name"]: (p["size"], recipe["palette"]["accent" if p["accent"] else "limb"])
             for p in proxies}
    for name, size, colour in (("blade", "bladeSize", "blade"),
                               ("crossguard", "crossguardSize", "grip"),
                               ("grip", "gripSize", "grip"),
                               ("shield", "shieldSize", "shield")):
        if name == "shield" and not recipe.get("hasShield", True):
            continue
        require(name not in boxes, "Duplicate assembly part")
        boxes[name] = recipe["equipment"][size], recipe["palette"][colour]
    return boxes


def validate_boxes(frame, expected):
    boxes = frame["boxes"]
    require(isinstance(boxes, list) and len(boxes) == len(expected)
            and {b.get("name") for b in boxes if isinstance(b, dict)} == set(expected),
            "Missing, duplicate or unexpected depth box")
    for box in boxes:
        require(set(box) == {"name", "position", "rotation", "size", "colour"},
                "Invalid depth-box fields")
        for key, count in (("position", 3), ("rotation", 4), ("size", 3), ("colour", 3)):
            vector(box[key], count, "Invalid depth-box " + key)
        require(abs(sum(n * n for n in box["rotation"]) - 1) <= 0.0001,
                "Depth-box quaternion is not unit length")
        require(all(n > 0 for n in box["size"]), "Depth-box dimensions must be positive")
        size, colour = expected[box["name"]]
        require(max(abs(a - b) for a, b in zip(box["size"], size)) <= 0.00001,
                "Depth-box assembly dimensions changed")
        require(all(0 <= n <= 1 for n in box["colour"])
                and max(abs(a - b) for a, b in zip(box["colour"], colour)) <= 0.00001,
                "Depth-box assembly colour changed")
    return {box["name"]: box for box in boxes}


def validate(root=ROOT, output=None, runtime=True, actor="hero"):
    root = Path(root)
    profile = family(actor)
    output = Path(output) if output else root / profile["output"]
    recipe = resolve_recipe(json.loads((root / profile["recipe"]).read_text()), root)
    data = json.loads((output / (profile["prefix"] + ".json")).read_text())
    validate_recipe(recipe, actor)
    finite(recipe)
    finite(data)
    require(type(data["version"]) is int and data["version"] == recipe["version"] == 2,
            "Unsupported sprite schema")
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
    require(actual.get("captureMode") == "lit" and actual.get("materialModels") == ["BSDF_PRINCIPLED"],
            "Production actor captures must retain the lit capture mode")
    for key in ("engine", "samples", "viewTransform", "look", "exposure", "gamma", "transparent", "motionBlur",
                "shadows", "displayDevice", "outputColourSpace", "ditherIntensity", "depthOfField", "compositing", "sequencer"):
        expected = recipe["render"][key]
        if key == "exposure":
            # Blender RNA stores exposure in binary32; compare its exact representation,
            # rather than accepting a tolerance or rounding the recorded observation.
            expected = struct.unpack(">f", struct.pack(">f", expected))[0]
        require(actual[key] == expected, "Actual render setting mismatch: " + key)
    require(actual["format"] == "PNG" and actual["colourMode"] == "RGBA" and actual["depth"] == "8"
            and actual["pixelAspect"] == [1, 1], "Actual image encoding mismatch")
    validate_capture_lights(actual, recipe["render"])
    require(data["directionsDegrees"] == recipe["directionsDegrees"] == [-135, -90, -45, 0, 45, 90, 135, 180],
            "Heading convention/mirroring mismatch")
    require(data["camera"] == recipe["camera"] and data["render"] == recipe["render"], "Capture settings drift")
    require(data["unsupported"] == recipe["unsupported"], "Unsupported-state declaration drift")
    require(data["canvasGrouping"] == recipe["canvasGrouping"], "Canvas grouping contract drift")
    require(data["coordinates"] == recipe["coordinates"], "Coordinate basis drift")
    require(data["coordinates"]["sourceToRuntime"] == [[-1, 0, 0], [0, 0, 1], [0, 1, 0]], "Source conversion mismatch")
    require(data["alpha"] == recipe["alpha"] and data["mipmaps"] is False, "Alpha/mip contract mismatch")
    require(recipe["runtimeTier"] == 128 and recipe["comparisonTier"] == 256,
            "Capture tier must not substitute a lower resolution")
    require(recipe["camera"] == {"pitchDegrees": 35, "yawDegrees": 45, "referenceHeightMetres": 1.85},
            "Fixed capture camera/footprint changed")
    require(recipe["canvasPaddingPixels"] == 4 and recipe["colourBleedPixels"] == 2
            and data["packingGutterPixels"] == recipe["packingGutterPixels"] == 1,
            "Capture padding/packing gutter contract changed")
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
        require(page["file"] == f"{profile['prefix']}-{index}.png", "Unexpected canonical page name")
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
    expected_files = {profile["prefix"] + ".json"} | {page["file"] for page in data["pages"]}
    require({path.name for path in output.iterdir() if path.is_file()} == expected_files, "Unexpected/missing generated output")

    poses = json.loads((root / recipe["pose"]).read_text())
    specs = {clip["name"]: clip for clip in recipe["clips"]}
    scope = profile["clips"]
    require(len(recipe["clips"]) == len(specs) == len(scope) and set(data["clips"]) == set(specs) == set(scope),
            "Clip scope mismatch")
    geometry = expected_boxes(recipe, poses)
    proxies = {p["name"]: p for p in poses["proxies"]}
    expected_frames = set()
    for name, spec in specs.items():
        clip = data["clips"][name]
        require(spec["mode"] == scope[name][0], "Clip sampling mode mismatch")
        if spec["mode"] == "action":
            per_phase = spec["samplesPerPhase"]
            require(type(per_phase) is int and 2 <= per_phase <= 16, "Invalid action sample count")
            count = 3 * (per_phase - 1) + 1
        else:
            count = spec["samples"]
            require(type(count) is int and 1 <= count <= 32, "Invalid clip sample count")
        require(count == scope[name][1], "Actor sample policy changed")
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
                require(clip["phases"][phase] == [
                    {"progress": i / (per_phase - 1), "sample": phase_index * (per_phase - 1) + i}
                    for i in range(per_phase)],
                        "Phase endpoints/aliases must include zero and one")
        if spec["mode"] == "reaction":
            require(clip.get("eventStart") == poses["clips"][name]["eventStart"],
                    "Reaction event start mismatch")
        for direction in range(8):
            for sample in range(count):
                expected_frames.add(f"{name}.d{direction}.s{sample}")
    require({frame["id"] for frame in data["frames"]} == expected_frames and len(data["frames"]) == len(expected_frames),
            "Duplicate/missing directional frames")
    rectangles = [[] for _ in pages]
    source_bounds = {}
    minimum_foot_y = math.inf
    required_markers = {"ground", "root", "footL", "footR", "handL", "handR", "rightGrip", "hilt", "bladeTip"}
    if profile["shield"]:
        required_markers.add("shieldGrip")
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
        crop = frame["crop"]
        require(isinstance(crop, list) and len(crop) == 4 and all(type(n) is int for n in crop),
                "Invalid source crop")
        cx, cy, cw, ch = crop
        require(cx >= 0 and cy >= 0 and cw == w and ch == h
                and cx + cw <= canvas["size"][0] and cy + ch <= canvas["size"][1],
                "Crop escapes the fixed source canvas or changes scale")
        vector(frame["pivot"], 2, "Invalid cropped pivot")
        require(frame["pivot"] == [canvas["pivot"][0] - cx, canvas["pivot"][1] - cy],
                "Crop changed world grounding/pivot")
        for a, b, c, d in rectangles[frame["page"]]:
            require(rect == [a, b, c, d] or x + w <= a or a + c <= x or y + h <= b or b + d <= y,
                    "Overlapping frame rectangles")
        rectangles[frame["page"]].append(rect)
        payload = b''.join(pixels[((y+row)*width+x)*4:((y+row)*width+x+w)*4] for row in range(h))
        require(frame.get("pixelsSHA256") == hashlib.sha256(payload).hexdigest(),
                "Frame pixel payload does not match its captured digest")
        bounds = alpha_bounds(width, height, pixels, rect)
        require(bounds is not None and bounds == frame["alphaBounds"], "Empty or changed alpha silhouette")
        gutter = recipe["packingGutterPixels"]
        require(bounds[0] >= gutter and bounds[1] >= gutter
                and bounds[2] <= w - gutter and bounds[3] <= h - gutter,
                "Visible pixels touch canvas/gutter")
        source_alpha = [cx + bounds[0], cy + bounds[1], cx + bounds[2], cy + bounds[3]]
        left, top = max(0, source_alpha[0] - gutter), max(0, source_alpha[1] - gutter)
        right = min(canvas["size"][0], source_alpha[2] + gutter)
        bottom = min(canvas["size"][1], source_alpha[3] + gutter)
        require(crop == [left, top, right - left, bottom - top],
                "Crop is not the lossless decoded-alpha bound plus gutter")
        require(set(frame["landmarks"]) == required_markers, "Missing registration/contact landmark")
        require(frame["landmarks"]["ground"] == [0, 0, 0], "Ground origin moved")
        require(set(frame["projectedLandmarks"]) == required_markers, "Missing projected landmark")
        for point in frame["landmarks"].values(): vector(point, 3, "Invalid world landmark")
        for point in frame["projectedLandmarks"].values(): vector(point, 2, "Invalid pixel landmark")
        for name, point in frame["landmarks"].items():
            horizontal, vertical = project(point, recipe["camera"])
            expected = [frame["pivot"][0] + horizontal * expected_scale,
                        frame["pivot"][1] - vertical * expected_scale]
            require(max(abs(a - b) for a, b in zip(expected, frame["projectedLandmarks"][name])) <= 0.02,
                    "Landmark camera/pivot projection drift")
        root_point = frame["landmarks"]["root"]
        require(abs(root_point[0]) <= 0.000001 and abs(root_point[2]) <= 0.000001, "Frame ROOT horizontal travel remains")
        boxes = validate_boxes(frame, geometry)
        for part, marker in (("foot.L", "footL"), ("foot.R", "footR"),
                             ("hand.L", "handL"), ("hand.R", "handR")):
            close(anchor(boxes[part], proxies[part]), frame["landmarks"][marker],
                  "Depth-box bone/contact landmark mismatch")
        equipment = recipe["equipment"]
        hilt = frame["landmarks"]["hilt"]
        close(boxes["crossguard"]["position"], hilt, "Depth-box hilt mismatch")
        for part, offset, marker in (("blade", [0, 0, equipment["bladeSize"][2] / 2], "hilt"),
                                     ("blade", [0, 0, -equipment["bladeSize"][2] / 2], "bladeTip"),
                                     ("grip", [0, 0, -0.09], "hilt"),
                                     ("crossguard", [0, 0, equipment["gripOffset"]], "rightGrip"),
                                     ("shield", [0, 0, equipment["gripOffset"]], "shieldGrip")):
            if part == "shield" and not profile["shield"]:
                continue
            point = [p + d for p, d in zip(boxes[part]["position"], rotate(boxes[part]["rotation"], offset))]
            close(point, frame["landmarks"][marker], "Depth-box equipment landmark mismatch")
        require(all(abs(abs(sum(a * b for a, b in zip(boxes[part]["rotation"],
                    boxes["crossguard"]["rotation"]))) - 1) <= 0.0001 for part in ("blade", "grip")),
                "Weapon depth boxes disagree on orientation")
        if frame["clip"] == "guard":
            yaw = math.radians(frame["yawDegrees"])
            facing = [0, math.sin(yaw / 2), 0, math.cos(yaw / 2)]
            close(boxes["shield"]["position"], rotate(facing, equipment["shieldHoldPosition"]),
                  "Guard shield is not in its braced position")
            require(abs(abs(sum(a * b for a, b in zip(boxes["shield"]["rotation"], facing))) - 1) <= 0.0001,
                    "Guard shield rotation changed")
        for foot in ("foot.L", "foot.R"):
            minimum_foot_y = min(minimum_foot_y, *(p[1] for p in box_corners(boxes[foot])))
        require(minimum_foot_y >= -0.00001, "Depth foot geometry below ground")
        projected = [project(point, recipe["camera"]) for box in boxes.values() for point in box_corners(box)]
        extrema = [min(p[0] for p in projected), max(p[0] for p in projected),
                   min(p[1] for p in projected), max(p[1] for p in projected)]
        key = frame["clip"], frame["direction"]
        previous = source_bounds.get(key, extrema)
        source_bounds[key] = [min(previous[0], extrema[0]), max(previous[1], extrema[1]),
                              min(previous[2], extrema[2]), max(previous[3], extrema[3])]
        if specs[frame["clip"]]["mode"] == "action":
            index = frame["sample"]
            stride = specs[frame["clip"]]["samplesPerPhase"] - 1
            phase_index = min(2, max(0, (index - 1) // stride))
            phase = ("windup", "active", "recovery")[phase_index]
            progress = (index - phase_index * stride) / stride
            markers = poses["clips"][frame["clip"]]["phases"]
            start = markers[phase]
            end = markers[("active", "recovery", "end")[phase_index]]
            require(frame["phase"] == phase and abs(frame["phaseProgress"] - progress) <= 0.000001,
                    "Frame action phase/progress mismatch")
            require(abs(frame["poseTime"] - (start + (end - start) * progress)) <= 0.000001,
                    "Frame authored phase time mismatch")
            require(frame.get("cycle") is None, "Action frame carries a locomotion cycle")
        elif specs[frame["clip"]]["mode"] == "cycle":
            require(abs(frame["cycle"] - frame["sample"] / clip["samples"]) < 0.000001
                    and 0 <= frame["cycle"] < 1, "Invalid loop sample")
            require(abs(frame["poseTime"] - frame["cycle"] * clip["duration"]) <= 0.000001,
                    "Frame locomotion time mismatch")
            require(frame.get("phase") is None and frame.get("phaseProgress") is None,
                    "Locomotion frame carries an action phase")
        elif specs[frame["clip"]]["mode"] == "reaction":
            source = poses["clips"][frame["clip"]]
            expected_time = source["eventStart"] + (source["duration"] - source["eventStart"]) * frame["sample"] / (clip["samples"] - 1)
            require(abs(frame["poseTime"] - expected_time) <= 0.000001
                    and frame.get("cycle") is None and frame.get("phase") is None
                    and frame.get("phaseProgress") is None, "Reaction pose time mismatch")
        else:
            require(frame["poseTime"] == 0 and frame.get("cycle") is None
                    and frame.get("phase") is None and frame.get("phaseProgress") is None,
                    "Still pose time mismatch")
    padding = recipe["canvasPaddingPixels"]
    for (name, direction), (left, right, bottom, top) in source_bounds.items():
        left = math.floor(left * expected_scale) - padding
        right = math.ceil(right * expected_scale) + padding
        bottom = math.floor(bottom * expected_scale) - padding
        top = math.ceil(top * expected_scale) + padding
        canvas = data["clips"][name]["canvases"][direction]
        require(canvas["size"] == [right - left, top - bottom] and canvas["pivot"] == [-left, top],
                "Fixed source canvas/pivot does not match depth geometry")
    require(abs(minimum_foot_y - data["minimumFootCornerY"]) <= 0.00001,
            "Reported minimum foot geometry does not match depth boxes")
    return {"frames": len(data["frames"]), "pages": len(pages), "rgba8BaseBytes": byte_count,
            "maximumCaptureProjectionErrorPixels": data["capture"]["maximumProjectionErrorPixels"]}


def validate_all(root=ROOT):
    return {actor: validate(root=root, actor=actor) for actor in FAMILIES}


def validate_scene(root=ROOT):
    """Resident candidate pages: one shared atlas per actor, plus the house replacement."""
    root = Path(root)
    result = validate_all(root)
    path = root / "sprites/scripts/house-validate.py"
    require(path.is_file(), "Missing mandatory house sprite validator")
    spec = importlib.util.spec_from_file_location("lauder_house_sprite_validation", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    result["house"] = module.validate(root=root)
    total = sum(proof["rgba8BaseBytes"] for proof in result.values())
    require(total <= 112 * 1024 * 1024, "Aggregate scene sprite allocation budget exceeded")
    return {"families": result, "rgba8BaseBytes": total, "maximumRGBA8Bytes": 112 * 1024 * 1024}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--actor", choices=(*FAMILIES, "all"), default="all")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--comparison", action="store_true")
    args = parser.parse_args()
    if args.actor == "all":
        if args.output is not None or args.comparison:
            parser.error("Choose one actor for a staging output/comparison")
        result = validate_scene()
    else:
        result = validate(output=args.output, runtime=not args.comparison, actor=args.actor)
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
