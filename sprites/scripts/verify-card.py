#!/usr/bin/env python3
"""Fixed-camera sprite raster oracle; no image fitting or gameplay-performance inference."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import read

ROOT = Path(__file__).resolve().parents[2]
TOLERANCE = 2
UV_CONVENTION = "RealityKit mesh top V=1; PNG atlas top-left; uvCorners are raw mesh plus material transform"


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


def actual_mask(raster):
    crop, pixels = raster
    return {(crop[0] + p % crop[2], crop[1] + p // crop[2])
            for p in range(crop[2] * crop[3])
            if min(pixels[p * 4:p * 4 + 3]) >= 160}


def compare_masks(expected, actual):
    require(expected, "empty_alpha_oracle")
    if not actual:
        return {"accepted": False, "reason": "sprite_missing", "expectedPixels": len(expected),
                "actualPixels": 0, "outsideTolerance": len(expected)}
    def covered(point, mask):
        x, y = point
        return any((x + dx, y + dy) in mask for dx in range(-TOLERANCE, TOLERANCE + 1)
                   for dy in range(-TOLERANCE, TOLERANCE + 1)
                   if dx * dx + dy * dy <= TOLERANCE * TOLERANCE)
    missed = sum(not covered(p, actual) for p in expected)
    added = sum(not covered(p, expected) for p in actual)
    return {"accepted": missed + added == 0,
            "reason": "registered" if missed + added == 0 else "alpha_registration",
            "expectedPixels": len(expected), "actualPixels": len(actual),
            "outsideTolerance": missed + added, "missedPixels": missed, "extraPixels": added}


def verify_uv_corners(sprite, frame, page, reflected=False):
    require(sprite.get("uvConvention") == UV_CONVENTION, "actual_uv_convention")
    corners = sprite["uvCorners"]
    require(len(corners) == 4 and all(len(p) == 2 for p in corners), "actual_uv_corner_shape")
    left, top = frame["rect"][0] / page["size"][0], frame["rect"][1] / page["size"][1]
    width, height = frame["rect"][2] / page["size"][0], frame["rect"][3] / page["size"][1]
    expected = [[left, top], [left + width, top], [left, top + height], [left + width, top + height]]
    # Actual raster probes established top V=1 for this RealityKit mesh. These values are
    # public mesh/material coordinates, not a claim to read the GPU's sampling coordinates.
    if not reflected:
        expected = [expected[2], expected[3], expected[0], expected[1]]
    require(all(math.dist(actual, wanted) < 0.00001 for actual, wanted in zip(corners, expected)),
            "actual_reflected_uv" if reflected else "actual_uv_corners")
    dx = [a - b for a, b in zip(corners[1], corners[0])]
    dy = [a - b for a, b in zip(corners[2], corners[0])]
    determinant = dx[0] * dy[1] - dx[1] * dy[0]
    require(math.isfinite(determinant) and abs(determinant - sprite["uvDeterminant"]) < 0.000001,
            "actual_uv_determinant")
    require(determinant > 0 if reflected else determinant < 0, "actual_uv_handedness")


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
    require(len(captures) == 3 and set(by_pass) == {"fiducials", "alpha", "context"}, "capture_passes")
    first = by_pass["fiducials"]["ready"]
    fixture = first["fixture"]
    frames = [f for f in atlas["frames"] if f["id"] == fixture["frameID"]]
    require(len(frames) == 1, "canonical_frame_missing")
    frame = frames[0]
    require(fixture["clip"] == frame["clip"] and fixture["direction"] == frame["direction"]
            and fixture["level"] in (-1, 0, 1), "fixture_identity")
    require(abs(first["reference"]["ground"][1] - fixture["level"] * 3) < 0.0001,
            "fixture_floor")
    for capture in captures:
        ready = capture["ready"]
        require(ready["fixture"] == fixture and ready["camera"] == first["camera"]
                and ready["reference"] == first["reference"], "fixture_changed_between_passes")
        require(ready["ruleClock"] == ready["initialRuleClock"] == first["ruleClock"], "rule_clock_advanced")
        require(set(ready["frame"]) == {"id", "clip", "direction", "sample", "page", "rect",
                                       "pivot", "alphaBounds", "projectedLandmarks"}
                and metadata_equal(ready["frame"], {key: frame[key] for key in ready["frame"]}),
                "canonical_frame_binding")
        page = atlas["pages"][frame["page"]]
        require(ready["page"] == page, "canonical_page_binding")
        require(abs(ready["pixelsPerMetre"] - atlas["pixelsPerMetre"]) < 0.0001, "capture_scale")
        require(sha(capture["png"]) == capture["sha256"], "screenshot_changed")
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
    verdict = compare_masks(expected_mask(frame, read(page_path), ground, ratio, raster_crop), actual_mask(raster))
    sprite = alpha["ready"]["sprite"]
    require(metadata_equal(sprite["ground"], first["reference"]["ground"]), "actual_ground")
    fault = fixture["fault"]
    colour = None
    if fault == "none":
        require(not fixture["negativeExpected"], "unexpected_negative_flag")
        require(verdict["accepted"], verdict["reason"])
        require(sprite["enabled"] and sprite["boundFrame"] == frame["id"], "actual_binding")
        require(sprite["page"] == frame["page"] and sprite["pageHash"] == page["sha256"], "actual_page")
        expected_uv = [frame["rect"][0] / page["size"][0], frame["rect"][1] / page["size"][1]]
        expected_scale = [frame["rect"][2] / page["size"][0], frame["rect"][3] / page["size"][1]]
        require(max(abs(a - b) for a, b in zip(sprite["uvOffset"], expected_uv)) < 0.00001
                and max(abs(a - b) for a, b in zip(sprite["uvScale"], expected_scale)) < 0.00001, "actual_uv")
        verify_uv_corners(sprite, frame, page)
        if fixture["ordinal"] == 0:
            require(fixture["id"] == "idle-d0-l-1", "first_colour_fixture")
            context_raster = decode(helper, by_pass["context"]["png"], output / "context", raster_crop)
            colour = context_colour(frame, read(page_path), ground, ratio, context_raster, atlas["pixelsPerMetre"])
            (output / "context-colour.json").write_text(json.dumps(colour, indent=2, sort_keys=True) + "\n")
            require(colour["passed"], "context_colour_return")
    else:
        require(fixture["negativeExpected"] and fault in {"missing", "flipped", "stale"}, "negative_identity")
        require(not verdict["accepted"], "negative_control_false_pass:" + fault)
        require(verdict["reason"] == ("sprite_missing" if fault == "missing" else "alpha_registration"),
                "negative_control_wrong_reason:" + fault)
        if fault == "missing":
            require(not sprite["enabled"], "negative_missing_not_bound")
        if fault == "flipped":
            verify_uv_corners(sprite, frame, page, reflected=True)
        if fault == "stale":
            require(sprite["boundFrame"] != frame["id"], "negative_stale_not_bound")
    result = {"fixture": fixture, "passed": True, "raster": verdict, "reference": reference,
              "contextColourReturn": colour,
              "tolerancePixels": TOLERANCE, "translationOrScaleFittedToSprite": False,
              "toleranceMetric": "symmetric Euclidean pixel neighbourhood",
              "atlasSHA256": sha(atlas_path), "selectedFrame": frame,
              "scope": "paused selected-frame calibration; not gameplay or GPU residency"}
    (output / "result.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    return result


def verify_coverage(results):
    positive = [r["fixture"] for r in results if not r["fixture"]["negativeExpected"]]
    wanted = {(clip, direction, level) for clip in ("idle", "run", "slash")
              for direction in range(8) for level in (-1, 0, 1)}
    require(len(positive) == 72
            and {(f["clip"], f["direction"], f["level"]) for f in positive} == wanted,
            "calibration_coverage")
    require(all(f["frameID"] == f"{f['clip']}.d{f['direction']}.s{0 if f['clip'] == 'idle' else 6}"
                and f["fault"] == "none" for f in positive), "calibration_samples")
    negative = [r["fixture"] for r in results if r["fixture"]["negativeExpected"]]
    require(len(negative) == 3 and {f["fault"] for f in negative} == {"missing", "flipped", "stale"}
            and all(f["frameID"] == "slash.d2.s6" and f["level"] == 0 for f in negative),
            "negative_coverage")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture_index", type=Path)
    parser.add_argument("--helper", type=Path, required=True)
    parser.add_argument("--atlas", type=Path, default=ROOT / "apple/sources/content/sprites/mannequin-atlas.json")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    records = json.loads(args.capture_index.read_text())
    args.output.mkdir(parents=True, exist_ok=False)
    results = [verify_fixture(args.atlas, records[n:n + 3], args.helper, args.output / str(n // 3))
               for n in range(0, len(records), 3)]
    verify_coverage(results)
    print(json.dumps({"passed": True, "fixtures": len(results)}))


if __name__ == "__main__":
    main()
