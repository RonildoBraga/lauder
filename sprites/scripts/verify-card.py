#!/usr/bin/env python3
"""Fixed-camera sprite raster oracle; no image fitting or gameplay-performance inference."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import read

ROOT = Path(__file__).resolve().parents[2]
TOLERANCE = 2
UV_CONVENTION = "Capture-projected mesh UVs; raw top V=1; mesh report includes actual mapped coordinates"
PASSES = ("fiducials", "alpha", "referenceDepth", "depth", "context")
CLIPS = ("idle", "run", "slash", "walk", "guard", "dodge")


class Failure(ValueError):
    pass


def require(value, reason):
    if not value:
        raise Failure(reason)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def metadata_equal(a, b):
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(metadata_equal(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(metadata_equal(x, y) for x, y in zip(a, b))
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return math.isfinite(a) and math.isfinite(b) and abs(a - b) <= 0.0001
    return a == b


def viewport(ready, image_size):
    camera = ready["camera"]
    x, y, w, h = camera["viewportRectPoints"]
    scale = camera["displayScale"]
    require(all(math.isfinite(v) for v in [x, y, w, h, scale]) and w > 0 and h > 0 and scale > 0,
            "invalid_viewport")
    rect = [x * scale, y * scale, w * scale, h * scale]
    require(rect[0] >= -1 and rect[1] >= -1
            and rect[0] + rect[2] <= image_size[0] + 1
            and rect[1] + rect[3] <= image_size[1] + 1, "viewport_outside_screenshot")
    require(abs(camera["viewportAspect"] - w / h) < 0.0001, "viewport_aspect")
    require(abs(camera["orthographicHeight"] - 14.998108857) < 0.001, "camera_span")
    return rect


def projected(point, ready, rect):
    camera = ready["camera"]
    forward = [b - a for a, b in zip(camera["eye"], camera["target"])]
    length = math.sqrt(dot(forward, forward))
    require(length > 0, "camera_basis")
    forward = [v / length for v in forward]
    require(max(abs(a - b) for a, b in zip(forward, [-0.579227971, -0.573576425, -0.579227971]))
            < 0.0001, "camera_orientation")
    right = [-forward[2], 0, forward[0]]
    length = math.sqrt(dot(right, right))
    right = [v / length for v in right]
    up = [right[1] * forward[2] - right[2] * forward[1],
          right[2] * forward[0] - right[0] * forward[2],
          right[0] * forward[1] - right[1] * forward[0]]
    delta = [v - e for v, e in zip(point, camera["eye"])]
    ppm = rect[3] / camera["orthographicHeight"]
    return [rect[0] + rect[2] / 2 + dot(delta, right) * ppm,
            rect[1] + rect[3] / 2 - dot(delta, up) * ppm]


def crop_rect(points, margin, image_size):
    x = max(0, math.floor(min(p[0] for p in points) - margin))
    y = max(0, math.floor(min(p[1] for p in points) - margin))
    right = min(image_size[0], math.ceil(max(p[0] for p in points) + margin))
    bottom = min(image_size[1], math.ceil(max(p[1] for p in points) + margin))
    require(right > x and bottom > y, "empty_crop")
    return [x, y, right - x, bottom - y]


def decode(helper, image, prefix, crop=None):
    args = [str(helper), str(image), str(prefix)] + ([str(v) for v in crop] if crop else ["--info"])
    result = subprocess.run(args, capture_output=True, text=True, timeout=30)
    require(result.returncode == 0, "native_decode_failed")
    info = json.loads(Path(str(prefix) + ".json").read_text())
    if crop is None:
        return info["imageSize"]
    data = Path(str(prefix) + ".rgba").read_bytes()
    require(info["crop"] == crop and len(data) == crop[2] * crop[3] * 4, "rgba_shape")
    return crop, data


def fiducials(ready, rect, raster):
    crop, data = raster
    points = {}
    for channel, name in enumerate(["ground", "right", "up"]):
        xs, ys = [], []
        for pixel in range(crop[2] * crop[3]):
            colour = data[pixel * 4:pixel * 4 + 3]
            if colour[channel] >= 160 and all(colour[c] <= 80 for c in range(3) if c != channel):
                xs.append(crop[0] + pixel % crop[2] + 0.5)
                ys.append(crop[1] + pixel // crop[2] + 0.5)
        require(len(xs) >= 2, "fiducial_missing:" + name)
        centre = [sum(xs) / len(xs), sum(ys) / len(ys)]
        expected = projected(ready["reference"][name], ready, rect)
        require(math.dist(centre, expected) <= TOLERANCE,
                "fiducial_projection:" + name)
        points[name] = centre
    expected_ppm = rect[3] / ready["camera"]["orthographicHeight"]
    measured_ppm = (points["right"][0] - points["ground"][0]) / 0.5
    require(abs(measured_ppm - expected_ppm) <= 4, "fiducial_scale")
    require(abs(points["right"][1] - points["ground"][1]) <= TOLERANCE, "fiducial_axis")
    return {"points": points, "cameraPixelsPerMetre": expected_ppm,
            "fiducialPixelsPerMetre": measured_ppm}


def expected_mask(frame, page, ground, ratio, crop):
    width, _, pixels = page
    x, y, w, h = frame["rect"]
    origin = [ground[0] - frame["pivot"][0] * ratio,
              ground[1] - frame["pivot"][1] * ratio]
    result = set()
    for row in range(crop[3]):
        sy = math.floor((crop[1] + row + 0.5 - origin[1]) / ratio)
        if not 0 <= sy < h:
            continue
        for col in range(crop[2]):
            sx = math.floor((crop[0] + col + 0.5 - origin[0]) / ratio)
            if 0 <= sx < w and pixels[((y + sy) * width + x + sx) * 4 + 3] >= 128:
                result.add((crop[0] + col, crop[1] + row))
    return result


def actual_mask(raster, threshold=160):
    crop, pixels = raster
    return {(crop[0] + p % crop[2], crop[1] + p // crop[2])
            for p in range(crop[2] * crop[3])
            if min(pixels[p * 4:p * 4 + 3]) >= threshold}


def outside_tolerance(points, mask):
    """One-sided distance, retaining the same fixed Euclidean two-pixel tolerance."""
    return {p for p in points if not any((p[0] + dx, p[1] + dy) in mask
            for dx in range(-TOLERANCE, TOLERANCE + 1)
            for dy in range(-TOLERANCE, TOLERANCE + 1)
            if dx * dx + dy * dy <= TOLERANCE * TOLERANCE)}


def compare_masks(expected, actual):
    require(expected, "empty_alpha_oracle")
    if not actual:
        return {"accepted": False, "reason": "sprite_missing", "expectedPixels": len(expected),
                "actualPixels": 0, "outsideTolerance": len(expected)}
    missed = len(outside_tolerance(expected, actual))
    added = len(outside_tolerance(actual, expected))
    return {"accepted": missed + added == 0,
            "reason": "registered" if missed + added == 0 else "alpha_registration",
            "expectedPixels": len(expected), "actualPixels": len(actual),
            "outsideTolerance": missed + added, "missedPixels": missed, "extraPixels": added}


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0]]


def rotate(point, quaternion):
    q, w = quaternion[:3], quaternion[3]
    twice = [2 * x for x in cross(q, point)]
    return [p + w * t + c for p, t, c in zip(point, twice, cross(q, twice))]


def source_geometry(frame):
    """Reconstruct the captured cuboid surfaces, independent of runtime mesh buffers."""
    require(len(frame["boxes"]) == 21, "source_box_count")
    faces = [([1, 0, 0], [0, 0, -1], [0, 1, 0]),
             ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
             ([0, 1, 0], [1, 0, 0], [0, 0, -1]),
             ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
             ([0, 0, 1], [1, 0, 0], [0, 1, 0]),
             ([0, 0, -1], [-1, 0, 0], [0, 1, 0])]
    positions, indices = [], []
    for box in frame["boxes"]:
        for normal, across, vertical in faces:
            start = len(positions)
            for horizontal, upwards in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
                local = [(n + horizontal * a + upwards * v) * s / 2
                         for n, a, v, s in zip(normal, across, vertical, box["size"])]
                positions.append([a + b for a, b in zip(box["position"], rotate(local, box["rotation"]))])
            indices.extend(start + i for i in (0, 1, 2, 2, 1, 3))
    return positions, indices


def geometry_hash(mesh):
    """Match the public Float32/UInt32 buffer bytes, not their JSON serialization."""
    data = bytearray()
    for field in ("positions", "rawUVs"):
        for value in mesh[field]:
            data.extend(struct.pack("<" + "f" * len(value), *value))
    for index in mesh["indices"]:
        data.extend(struct.pack("<I", index))
    return hashlib.sha256(data).hexdigest()


def verify_mesh(ready, atlas, requested):
    sprite, mesh = ready["sprite"], ready["mesh"]
    flat = ready["fixture"]["fault"] == "flat"
    reflected = ready["fixture"]["fault"] == "flipped"
    require(sprite.get("uvConvention") == UV_CONVENTION, "actual_uv_convention")
    bound = [f for f in atlas["frames"] if f["id"] == sprite["boundFrame"]]
    require(len(bound) == 1, "actual_bound_frame_missing")
    frame = bound[0]
    stale = ready["fixture"]["fault"] == "stale"
    expected_binding = f"idle.d{requested['direction']}.s0" if stale else requested["id"]
    require(frame["id"] == expected_binding, "actual_binding")
    page = atlas["pages"][frame["page"]]
    require(sprite["page"] == frame["page"] and sprite["pageHash"] == page["sha256"], "actual_page")
    offset = [frame["rect"][0] / page["size"][0], frame["rect"][1] / page["size"][1]]
    scale = [frame["rect"][2] / page["size"][0], frame["rect"][3] / page["size"][1]]
    require(metadata_equal(sprite["uvOffset"], offset) and metadata_equal(sprite["uvScale"], scale),
            "actual_material_uv")
    for name, dimensions in (("positions", 3), ("rawUVs", 2), ("mappedUVs", 2), ("worldPositions", 3)):
        require(isinstance(mesh.get(name), list) and all(isinstance(p, list) and len(p) == dimensions
                and all(isinstance(v, (int, float)) and math.isfinite(v) for v in p) for p in mesh[name]),
                "actual_mesh_shape:" + name)
    count = 4 if flat else 504
    require(all(len(mesh[name]) == count for name in ("positions", "rawUVs", "mappedUVs", "worldPositions"))
            and sprite["meshVertexCount"] == count, "actual_mesh_vertex_count")
    require(isinstance(mesh.get("indices"), list) and all(type(v) is int and 0 <= v < count
            for v in mesh["indices"]), "actual_mesh_indices")
    require(mesh["sha256"] == geometry_hash(mesh) == sprite["meshSHA256"], "actual_mesh_hash")
    require(sprite["geometryMode"] == ("flat-card-control" if flat else "depth-mesh")
            and sprite["meshFrame"] == ("flat-control" if flat else frame["id"]), "actual_mesh_identity")
    require(sprite["meshTriangleCount"] == len(mesh["indices"]) // 3, "actual_mesh_triangle_count")
    ground = ready["reference"]["ground"]
    if flat:
        positions = [[-.5, -.5, 0], [.5, -.5, 0], [-.5, .5, 0], [.5, .5, 0]]
        indices, uvs = [0, 1, 2, 2, 1, 3], [[0, 0], [1, 0], [0, 1], [1, 1]]
        pitch = math.radians(atlas["camera"]["pitchDegrees"])
        yaw = math.radians(atlas["camera"]["yawDegrees"])
        width, height = frame["rect"][2:]
        world = []
        for p in positions:
            x = (width * (p[0] + .5) - frame["pivot"][0]) / atlas["pixelsPerMetre"]
            y = (frame["pivot"][1] - height * (.5 - p[1])) / atlas["pixelsPerMetre"] / math.cos(pitch)
            world.append([ground[0] + x * math.cos(yaw), ground[1] + y, ground[2] - x * math.sin(yaw)])
    else:
        positions, indices = source_geometry(frame)
        yaw, pitch = (math.radians(atlas["camera"][key]) for key in ("yawDegrees", "pitchDegrees"))
        right = [math.cos(yaw), 0, -math.sin(yaw)]
        up = [-math.sin(yaw) * math.sin(pitch), math.cos(pitch), -math.cos(yaw) * math.sin(pitch)]
        uvs = []
        # Use the actual resource positions for projection too. This checks the material
        # mapping of every source surface rather than inferring it from a quad getter.
        for point in mesh["positions"]:
            px = dot(point, right) * atlas["pixelsPerMetre"] + frame["pivot"][0]
            py = frame["pivot"][1] - dot(point, up) * atlas["pixelsPerMetre"]
            uvs.append([px / frame["rect"][2], py / frame["rect"][3] if reflected else 1 - py / frame["rect"][3]])
        world = [[v + g for v, g in zip(p, ground)] for p in mesh["positions"]]
    require(metadata_equal(mesh["positions"], positions), "actual_mesh_source_positions")
    require(mesh["indices"] == indices, "actual_mesh_source_indices")
    require(metadata_equal(mesh["rawUVs"], uvs), "actual_reflected_uv" if reflected else "actual_mesh_uv")
    mapped = [[o + v * s for o, v, s in zip(offset, uv, scale)] for uv in mesh["rawUVs"]]
    require(metadata_equal(mesh["mappedUVs"], mapped), "actual_mesh_material_uv")
    require(metadata_equal(mesh["worldPositions"], world), "actual_mesh_world_positions")
    return {"geometryMode": sprite["geometryMode"], "boundFrame": frame["id"],
            "vertices": count, "triangles": len(indices) // 3, "sha256": mesh["sha256"],
            "sourceAndMaterialProjectionVerified": True}


def context_colour(frame, page, ground, ratio, raster, atlas_ppm):
    """First-fixture colour-return sanity only; no exposure fit or general colour approval."""
    page_width, _, pixels = page
    x, y, width, height = frame["rect"]
    crop, actual = raster
    origin = [ground[0] - frame["pivot"][0] * ratio, ground[1] - frame["pivot"][1] * ratio]
    samples, seen = [], set()
    for row in range(1, height - 1):
        above_ground = (frame["pivot"][1] - row - 0.5) / (atlas_ppm * math.cos(math.radians(35)))
        if above_ground < 1.2:
            continue
        for col in range(1, width - 1):
            index = ((y + row) * page_width + x + col) * 4
            colour = pixels[index:index + 3]
            if pixels[index + 3] != 255 or max(colour) - min(colour) < 32 or max(colour) >= 240:
                continue
            flat = True
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    neighbour = ((y + row + dy) * page_width + x + col + dx) * 4
                    if pixels[neighbour + 3] != 255 or max(abs(a - b) for a, b in
                        zip(colour, pixels[neighbour:neighbour + 3])) > 2:
                        flat = False
            if not flat:
                continue
            target = (math.floor(origin[0] + (col + 0.5) * ratio),
                      math.floor(origin[1] + (row + 0.5) * ratio))
            if target in seen:
                continue
            seen.add(target)
            px, py = target[0] - crop[0], target[1] - crop[1]
            require(0 <= px < crop[2] and 0 <= py < crop[3], "context_colour_crop")
            offset = (py * crop[2] + px) * 4
            observed = list(actual[offset:offset + 3])
            delta = max(abs(a - b) for a, b in zip(colour, observed))
            samples.append({"pixel": list(target), "expectedRGB": list(colour),
                            "actualRGB": observed, "maximumChannelDelta": delta})
            if len(samples) == 32:
                break
        if len(samples) == 32:
            break
    matches = sum(s["maximumChannelDelta"] <= 12 for s in samples)
    return {"passed": matches >= 4, "candidatePixels": len(samples), "matches": matches,
            "requiredMatches": 4, "maximumChannelMargin": 12,
            "whitePixels": sum(min(s["actualRGB"]) >= 240 for s in samples), "samples": samples,
            "scope": "first-fixture colour-return sanity, not colour, art or depth acceptance"}


def verify_fixture(atlas_path, captures, helper, output):
    output = Path(output)
    output.mkdir(parents=True, exist_ok=False)
    atlas_path = Path(atlas_path)
    atlas = json.loads(atlas_path.read_text())
    by_pass = {c["ready"]["pass"]: c for c in captures}
    require(len(captures) == len(PASSES)
            and [c["ready"]["pass"] for c in captures] == list(PASSES), "capture_passes")
    first = by_pass["fiducials"]["ready"]
    fixture = first["fixture"]
    frames = [f for f in atlas["frames"] if f["id"] == fixture["frameID"]]
    require(len(frames) == 1, "canonical_frame_missing")
    frame = frames[0]
    require(fixture["clip"] == frame["clip"] and fixture["direction"] == frame["direction"]
            and fixture["level"] in (-1, 0, 1) and fixture["cover"] in ("none", "front", "behind"),
            "fixture_identity")
    require(abs(first["reference"]["ground"][1] - fixture["level"] * 3) < 0.0001,
            "fixture_floor")
    meshes = []
    for pass_index, capture in enumerate(captures):
        ready = capture["ready"]
        require(ready["version"] == 2 and ready["state"] == "ready"
                and ready["epoch"] == fixture["ordinal"] * len(PASSES) + pass_index, "capture_epoch")
        require(ready["fixture"] == fixture and ready["camera"] == first["camera"]
                and ready["reference"] == first["reference"], "fixture_changed_between_passes")
        require(ready["ruleClock"] == ready["initialRuleClock"] == first["ruleClock"], "rule_clock_advanced")
        require(set(ready["frame"]) == {"id", "clip", "direction", "sample", "page", "rect",
                                       "pivot", "alphaBounds", "projectedLandmarks", "crop", "boxes"}
                and metadata_equal(ready["frame"], {key: frame[key] for key in ready["frame"]}),
                "canonical_frame_binding")
        page = atlas["pages"][frame["page"]]
        require(ready["page"] == page, "canonical_page_binding")
        require(abs(ready["pixelsPerMetre"] - atlas["pixelsPerMetre"]) < 0.0001, "capture_scale")
        require(sha(capture["png"]) == capture["sha256"], "screenshot_changed")
        require(metadata_equal(ready["sprite"]["ground"], first["reference"]["ground"]), "actual_ground")
        meshes.append(verify_mesh(ready, atlas, frame))
    require(all(m == meshes[0] for m in meshes), "mesh_changed_between_passes")
    alpha = by_pass["alpha"]
    info = decode(helper, alpha["png"], output / "image")
    rect = viewport(first, info)
    marker_points = [projected(p, first, rect) for p in first["reference"].values()]
    marker_crop = crop_rect(marker_points, 12, info)
    marker_raster = decode(helper, by_pass["fiducials"]["png"], output / "fiducials", marker_crop)
    reference = fiducials(first, rect, marker_raster)
    ground = reference["points"]["ground"]
    ratio = reference["cameraPixelsPerMetre"] / atlas["pixelsPerMetre"]
    x = ground[0] - frame["pivot"][0] * ratio
    y = ground[1] - frame["pivot"][1] * ratio
    raster_crop = crop_rect([[x, y], [x + frame["rect"][2] * ratio, y + frame["rect"][3] * ratio]], 12, info)
    raster = decode(helper, alpha["png"], output / "alpha", raster_crop)
    page = atlas["pages"][frame["page"]]
    page_path = atlas_path.parent / page["file"]
    require(sha(page_path) == page["sha256"], "atlas_page_changed")
    canonical = expected_mask(frame, read(page_path), ground, ratio, raster_crop)
    silhouette = actual_mask(raster)
    verdict = compare_masks(canonical, silhouette)
    depth_reference = actual_mask(decode(helper, by_pass["referenceDepth"]["png"],
                                        output / "reference-depth", raster_crop), threshold=240)
    depth_actual = actual_mask(decode(helper, by_pass["depth"]["png"],
                                     output / "depth", raster_crop), threshold=240)
    require(depth_reference, "empty_depth_reference")
    require(not outside_tolerance(depth_reference, canonical), "depth_reference_outside_canonical")
    depth_verdict = compare_masks(depth_reference, depth_actual)
    sprite = alpha["ready"]["sprite"]
    fault = fixture["fault"]
    colour = None
    cover = None
    if fault == "none":
        require(not fixture["negativeExpected"], "unexpected_negative_flag")
        require(verdict["accepted"], verdict["reason"])
        require(depth_verdict["accepted"], "depth_" + depth_verdict["reason"])
        require(sprite["enabled"] and sprite["boundFrame"] == frame["id"], "actual_binding")
        require(by_pass["depth"]["ready"]["sprite"]["enabled"], "depth_sprite_disabled")
        if fixture["cover"] != "none":
            require(frame["id"] == "run.d3.s6" and fixture["level"] == 0, "cover_fixture_identity")
            removed = len(outside_tolerance(silhouette, depth_actual))
            if fixture["cover"] == "front":
                require(removed >= 3 and depth_actual, "front_cover_did_not_occlude")
            else:
                require(compare_masks(silhouette, depth_actual)["accepted"], "behind_cover_removed_body")
            cover = {"placement": fixture["cover"], "removedBeyondTolerance": removed,
                     "remainingPixels": len(depth_actual)}
        if fixture["ordinal"] == 0:
            require(fixture["id"] == "idle-d0-l-1", "first_colour_fixture")
            context_raster = decode(helper, by_pass["context"]["png"], output / "context", raster_crop)
            colour = context_colour(frame, read(page_path), ground, ratio, context_raster, atlas["pixelsPerMetre"])
            (output / "context-colour.json").write_text(json.dumps(colour, indent=2, sort_keys=True) + "\n")
            require(colour["passed"], "context_colour_return")
    else:
        require(fixture["negativeExpected"] and fixture["cover"] == "none"
                and fault in {"missing", "flipped", "stale", "flat"}, "negative_identity")
        if fault == "flat":
            require(verdict["accepted"], "flat_control_alpha_registration")
            require(not depth_verdict["accepted"] and depth_verdict["reason"] == "alpha_registration",
                    "flat_depth_control_false_pass")
        else:
            require(not verdict["accepted"], "negative_control_false_pass:" + fault)
            require(verdict["reason"] == ("sprite_missing" if fault == "missing" else "alpha_registration"),
                    "negative_control_wrong_reason:" + fault)
        if fault == "missing":
            require(not sprite["enabled"], "negative_missing_not_bound")
        if fault == "stale":
            require(sprite["boundFrame"] != frame["id"], "negative_stale_not_bound")
    result = {"fixture": fixture, "passed": True, "raster": verdict, "reference": reference,
              "depth": depth_verdict, "actualMesh": meshes[0], "cover": cover,
              "depthReferencePixels": len(depth_reference), "depthWhiteThreshold": 240,
              "contextColourReturn": colour,
              "tolerancePixels": TOLERANCE, "translationOrScaleFittedToSprite": False,
              "toleranceMetric": "symmetric Euclidean pixel neighbourhood",
              "atlasSHA256": sha(atlas_path), "selectedFrame": frame,
              "scope": "paused selected-frame calibration; not gameplay or GPU residency"}
    (output / "result.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    return result


def verify_coverage(results):
    positive = [r["fixture"] for r in results if not r["fixture"]["negativeExpected"]]
    wanted = {(clip, direction, level) for clip in CLIPS
              for direction in range(8) for level in (-1, 0, 1)}
    ordinary = [f for f in positive if f["cover"] == "none"]
    require(len(positive) == 146 and len(ordinary) == 144
            and {(f["clip"], f["direction"], f["level"]) for f in ordinary} == wanted,
            "calibration_coverage")
    require(all(f["frameID"] == f"{f['clip']}.d{f['direction']}.s{0 if f['clip'] in ('idle', 'guard') else 6}"
                and f["fault"] == "none" for f in positive), "calibration_samples")
    occluders = [f for f in positive if f["cover"] != "none"]
    require(len(occluders) == 2 and {f["cover"] for f in occluders} == {"front", "behind"}
            and all(f["frameID"] == "run.d3.s6" and f["level"] == 0 for f in occluders), "cover_coverage")
    negative = [r["fixture"] for r in results if r["fixture"]["negativeExpected"]]
    require(len(negative) == 4 and {f["fault"] for f in negative} == {"missing", "flipped", "stale", "flat"}
            and all(f["frameID"] == ("run.d3.s6" if f["fault"] == "flat" else "slash.d2.s6")
                    and f["level"] == 0 and f["cover"] == "none" for f in negative),
            "negative_coverage")
    require([r["fixture"]["ordinal"] for r in results] == list(range(150)), "fixture_order")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture_index", type=Path)
    parser.add_argument("--helper", type=Path, required=True)
    parser.add_argument("--atlas", type=Path, default=ROOT / "apple/sources/content/sprites/mannequin-atlas.json")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    records = json.loads(args.capture_index.read_text())
    args.output.mkdir(parents=True, exist_ok=False)
    results = [verify_fixture(args.atlas, records[n:n + len(PASSES)], args.helper,
                              args.output / str(n // len(PASSES)))
               for n in range(0, len(records), len(PASSES))]
    verify_coverage(results)
    print(json.dumps({"passed": True, "fixtures": len(results)}))


if __name__ == "__main__":
    main()
