"""Portable checks for the deliberately small neutral-colour lighting proof."""
import json
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import alpha_bounds, read
from validate import ROOT, all_inputs, family, finite, relative, sha, vector
from export import project, canvases

OUTPUT = "sprites/atlas/pilots/candle"
MANIFEST = "candle-pilot-atlas.json"
MODE = "neutral-albedo-idle-pilot"
MAXIMUM = 4 * 1024 * 1024
SCENE_MAXIMUM = 112 * 1024 * 1024
PRODUCERS = ["sprites/scripts/" + name for name in ("candle-export.py", "candle-validate.py", "candle_atlas.py")]


def require(condition, reason):
    if not condition:
        raise ValueError("Candle atlas: " + reason)


def recipes(root=ROOT):
    return {actor: json.loads((Path(root) / family(actor)["recipe"]).read_text()) for actor in ("hero", "sentry")}


def inputs(root=ROOT):
    return sorted(set(PRODUCERS).union(*(set(all_inputs(recipe)) for recipe in recipes(root).values())))


def allocation(root=ROOT):
    root = Path(root)
    names = [root / family(actor)["output"] / (family(actor)["prefix"] + ".json") for actor in ("hero", "sentry")]
    names.append(root / "sprites/atlas/environment/house/house-sprites.json")
    counts = [json.loads(path.read_text())["rgba8BaseBytes"] for path in names]
    require(all(type(n) is int and n > 0 for n in counts), "invalid control allocation")
    return sum(counts)


def validate(root=ROOT, output=None):
    root = Path(root)
    folder = Path(output) if output is not None else root / OUTPUT
    data = json.loads((folder / MANIFEST).read_text())
    finite(data)
    require(set(data) == {"version", "mode", "camera", "pixelsPerMetre", "pages", "actors",
                          "rgba8BaseBytes", "inputs", "capture"}
            and type(data["version"]) is int and data["version"] == 1 and data["mode"] == MODE, "unsupported proof format")
    require(data["camera"] == {"pitchDegrees": 35, "yawDegrees": 45}, "fixed camera changed")
    ppm = 128 / (1.85 * math.cos(math.radians(35)))
    require(type(data["pixelsPerMetre"]) in (float, int) and abs(data["pixelsPerMetre"] - ppm) < .000001, "fixed world scale changed")
    require(set(data["inputs"]) == set(inputs(root)), "incomplete input coverage")
    for name, digest in data["inputs"].items():
        require(sha(root / relative(name)) == digest, "changed producer/input: " + name)
    require(isinstance(data["pages"], list) and len(data["pages"]) == 1, "expected one bounded page")
    page = data["pages"][0]
    require(set(page) == {"file", "size", "sha256"} and page["file"] == "candle-pilot-atlas-0.png", "invalid page identity")
    width, height, pixels = read(folder / page["file"], 2048)
    require(page["size"] == [width, height] and page["sha256"] == sha(folder / page["file"]), "page bytes/dimensions changed")
    count = width * height * 4
    require(count == data["rgba8BaseBytes"] <= MAXIMUM and allocation(root) + count <= SCENE_MAXIMUM, "image allocation exceeds unchanged bounds")
    require({p.name for p in folder.iterdir() if p.is_file()} == {MANIFEST, page["file"]}, "undeclared generated output")
    require(isinstance(data["actors"], dict) and set(data["actors"]) == {"hero", "sentry"}
            and isinstance(data["capture"], dict) and set(data["capture"]) == {"hero", "sentry"}, "actor scope changed")
    occupied = []
    source_recipes = recipes(root)
    for actor in ("hero", "sentry"):
        recipe = source_recipes[actor]
        canonical = json.loads((root / family(actor)["output"] / (family(actor)["prefix"] + ".json")).read_text())
        reference = {f["direction"]: f for f in canonical["frames"] if f["clip"] == "idle" and f["sample"] == 0}
        frames = data["actors"][actor]
        require(isinstance(frames, list) and len(frames) == 8 and [f["direction"] for f in frames] == list(range(8)), "expected eight idle headings")
        scope = {**recipe, "clips": [{"name": "idle", "mode": "still", "samples": 1}]}
        canvas = canvases(frames, scope, ppm)
        for frame in frames:
            direction = frame["direction"]
            require(frame["id"] == f"idle.d{direction}.s0" and frame["clip"] == "idle" and frame["sample"] == 0
                    and frame.get("phase") is None and frame.get("cycle") is None, "proof is fixed idle, not another animation")
            for key in ("boxes", "landmarks", "poseTime", "yawDegrees"):
                require(frame[key] == reference[direction][key], "source pose/assembly changed: " + key)
            rect, crop = frame["rect"], frame["crop"]
            require(frame["page"] == 0 and type(frame["page"]) is int and len(rect) == len(crop) == 4
                    and all(type(v) is int for v in rect + crop)
                    and rect[0] >= 0 and rect[1] >= 0 and rect[2] > 0 and rect[3] > 0
                    and rect[0] + rect[2] <= width and rect[1] + rect[3] <= height, "invalid packed rect")
            source = canvas[f"idle.d{direction}"]
            require(frame["sourceSize"] == source["size"] and crop[0] >= 0 and crop[1] >= 0 and crop[2:] == rect[2:]
                    and crop[0] + crop[2] <= source["size"][0] and crop[1] + crop[3] <= source["size"][1], "crop changes source canvas")
            require(frame["pivot"] == [source["pivot"][i] - crop[i] for i in range(2)], "crop changes ground pivot")
            vector(frame["pivot"], 2, "invalid pivot")
            bounds = alpha_bounds(width, height, pixels, rect)
            require(bounds == frame["alphaBounds"] and bounds is not None
                    and bounds[0] >= 1 and bounds[1] >= 1 and bounds[2] <= rect[2] - 1 and bounds[3] <= rect[3] - 1,
                    "visible alpha lacks safe border")
            require(any(pixels[((rect[1] + y) * width + rect[0] + x) * 4 + 3] >= 128
                        for y in range(rect[3]) for x in range(rect[2])), "no pixels survive alpha test")
            require(all(rect[0] + rect[2] <= other[0] or other[0] + other[2] <= rect[0]
                        or rect[1] + rect[3] <= other[1] or other[1] + other[3] <= rect[1] for other in occupied), "frames overlap")
            occupied.append(rect)
            left, top = source["projectedOrigin"]
            expected = {name: [project(point, recipe)[0] * ppm - left - crop[0],
                               top - project(point, recipe)[1] * ppm - crop[1]] for name, point in frame["landmarks"].items()}
            require(frame["projectedLandmarks"] == expected, "landmark projection changed")
        capture = data["capture"][actor]
        require(capture["frameCount"] == 8 and capture["maximumProjectionErrorPixels"] <= .02
                and capture["openArtistSceneTouched"] is False
                and capture["sourceBefore"] == capture["sourceAfter"] == data["inputs"][recipe["blend"]], "invalid source/camera capture evidence")
        require(capture["linkedInputs"] == {"blender/animations/mannequin/original-party.blend": data["inputs"]["blender/animations/mannequin/original-party.blend"]}, "linked source changed")
        actual = capture["actualSettings"]
        require(actual["captureMode"] == "albedo" and actual["materialModels"] == ["EMISSION"]
                and actual["exposure"] == 0 and actual["gamma"] == 1 and actual["viewTransform"] == "Standard"
                and actual["look"] == "None" and actual["displayDevice"] == "sRGB"
                and actual["transparent"] is True and actual["shadows"] is False
                and not set(actual) & {"key", "fill"}, "neutral capture contains baked illumination")
    return {"actors": 2, "frames": 16, "pages": 1, "rgba8BaseBytes": count,
            "sceneWithPilotRGBA8Bytes": allocation(root) + count, "maximumSceneRGBA8Bytes": SCENE_MAXIMUM}
