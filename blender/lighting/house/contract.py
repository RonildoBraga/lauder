"""Portable source, geometry, atlas and provenance checks for the playable lighting preview."""
from collections import Counter
import json
import math
from pathlib import Path

from shared import numeric

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = "blender/lighting/house/house-lighting.blend"
HOUSE = "blender/levels/house/house.blend"
WORLD = "apple/sources/content/house-level.json"
OUTPUT = "apple/sources/content/lighting/house-lighting.json"
TEXTURE = "apple/sources/content/lighting/house-indirect.rgba16f"
RECEIPT = "blender/lighting/house/manifest.json"
TOOLS = ["blender/lighting/house/" + n for n in ["create.py", "bake.py", "contract.py", "shared.py"]] + [
    "blender/lighting/room-comparison/bake.py", "blender/lighting/room-comparison/validate.py"]
INPUTS = [HOUSE, WORLD, "blender/levels/house/manifest.json"]
ZONES = {"outside", "cellar", "ground", "upper"}
SIZE, BYTE_COUNT = numeric.SIZE, numeric.BYTE_COUNT
canonical, sha, digest, finite, vector = numeric.canonical, numeric.sha, numeric.digest, numeric.finite, numeric.vector


def require(condition, reason):
    if not condition:
        raise ValueError("House lighting: " + reason)


def allocation(root=ROOT):
    prior = numeric.allocation(root)
    total = prior["combinedBaseBytes"] + BYTE_COUNT
    require(total <= numeric.MAXIMUM_BASE_BYTES, "aggregate texture allocation exceeds 112 MiB")
    return {"existingIncludingRoomBytes": prior["combinedBaseBytes"], "houseIndirectBytes": BYTE_COUNT,
            "combinedBaseBytes": total, "maximumBaseBytes": numeric.MAXIMUM_BASE_BYTES}


def expected_owners(world):
    return {(scope, n["id"]): n for scope in ("environment", "stage")
            for n in world["presentation"][scope]["nodes"] if n.get("box") and not n["box"]["unlit"]}


def geometry(value, limit):
    p, n, u, indices = value["positions"], value["normals"], value.get("uvs"), value["indices"]
    require(isinstance(p, list) and 3 <= len(p) <= limit and all(vector(v) for v in p), "invalid positions")
    require(len(n) == len(p) and all(vector(v) and abs(sum(x*x for x in v)-1) < .001 for v in n), "invalid normals")
    require(isinstance(indices, list) and len(indices) % 3 == 0 and len(indices) >= 3
            and all(type(i) is int and 0 <= i < len(p) for i in indices), "invalid triangles")
    if u is not None:
        require(len(u) == len(p) and all(vector(v, 2) and all(0 <= x <= 1 for x in v) for v in u), "invalid UVs")
    for start in range(0, len(indices), 3):
        a, b, c = [p[indices[start+i]] for i in range(3)]
        ab, ac = [[b[i]-a[i] for i in range(3)], [c[i]-a[i] for i in range(3)]]
        cross = [ab[1]*ac[2]-ab[2]*ac[1], ab[2]*ac[0]-ab[0]*ac[2], ab[0]*ac[1]-ab[1]*ac[0]]
        length = math.sqrt(sum(x*x for x in cross))
        require(length > 1e-10 and sum(cross[i]*n[indices[start]][i] for i in range(3))/length > .999,
                "triangle winding disagrees with normal")


def triangle_key(points):
    return tuple(sorted(tuple(round(v, 4) for v in point) for point in points))


def world_point(matrix, point):
    return [sum(matrix[c][r]*point[c] for c in range(3))+matrix[3][r] for r in range(3)]


def surface_zone(point, normal, world):
    """Classify room-facing surfaces, including doors inset into an exterior wall."""
    layout = world["layout"]
    sample = [point[i] + normal[i] * .04 for i in range(3)]
    zones = {-1: "cellar", 0: "ground", 1: "upper"}
    for volume in layout["interiorVolumes"]:
        a, b, c, d = volume["bounds"]
        floor = next(x for x in layout["levels"] if x["id"] == volume["level"])
        if floor["elevation"] <= sample[1] < floor["elevation"] + 3:
            if a < sample[0] < c and b < sample[2] < d:
                return zones[volume["level"]]
            # The current schema's door portals belong to the ground level. A
            # bar's room-facing plane can sit within the wall slab, behind its
            # interior boundary; sample beyond that slab only through a portal.
            if volume["level"] != 0:
                continue
            for axis, low, high in ((0, a, c), (2, b, d)):
                inward = normal[axis]
                if abs(inward) < .999:
                    continue
                edge = low if inward > 0 else high
                lo, hi = (0, 2) if axis == 0 else (1, 3)
                walls = [w["bounds"] for w in floor["walls"] if w["role"] == "shell"
                         and abs(w["bounds"][hi if inward > 0 else lo] - edge) < .0001]
                if not walls:
                    continue
                outer = min(w[lo] for w in walls) if inward > 0 else max(w[hi] for w in walls)
                if not min(edge, outer) <= point[axis] <= max(edge, outer):
                    continue
                across, along = (0, 1) if axis == 0 else (1, 0)
                for door in layout["doorways"]:
                    if "outdoors" in door["spaces"] and door["alongX"] == (axis == 2) \
                            and abs(door["centre"][across] - edge) <= abs(outer-edge) + .0001 \
                            and abs(point[2 if axis == 0 else 0] - door["centre"][along]) < door["width"] / 2:
                        return zones[volume["level"]]
    return "outside"


def validate(value, data, world, world_hash):
    require(set(value) == {"version", "id", "camera", "worldSHA256", "parts", "blockers", "lights", "atlas"}
            and type(value["version"]) is int and value["version"] == 1 and value["id"] == "house-lighting", "invalid root contract")
    require(value["worldSHA256"] == world_hash, "stale world geometry")
    camera = value["camera"]
    require(set(camera) == {"nativeExposure"} and finite(camera["nativeExposure"])
            and 0 <= camera["nativeExposure"] <= 4, "invalid camera exposure")
    owners = expected_owners(world)
    parts, seen, triangles, uvs = value["parts"], set(), {}, []
    face_areas, expected_blockers = {}, Counter()
    require(isinstance(parts, list) and 1 <= len(parts) <= 1000, "invalid part count")
    for part in parts:
        require(set(part) == {"id", "ownerScope", "ownerNodeID", "zone", "positions", "normals", "uvs",
                             "indices", "colour", "roughness", "metallic", "indirect", "physical", "worldMatrix"},
                "invalid part fields")
        key = (part["ownerScope"], part["ownerNodeID"])
        require(key in owners and part["id"] not in seen and isinstance(part["id"], str), "invalid/duplicate owner part")
        seen.add(part["id"])
        require(part["zone"] in ZONES and type(part["indirect"]) is bool and type(part["physical"]) is bool
                and not (part["indirect"] and part["zone"] == "outside"), "invalid lighting ownership")
        require(not (part["physical"] and part["ownerScope"] == "stage"), "dynamic stage part cannot be permanent blocker")
        geometry(part, 1000)
        triangles[key] = triangles.get(key, 0) + len(part["indices"]) // 3
        size = owners[key]["box"]["size"]
        require(all(abs(p[i]) <= size[i]/2 + .00002 for p in part["positions"] for i in range(3)),
                "local geometry exceeds original box")
        require(part["colour"] == owners[key]["box"]["colour"]
                and part["roughness"] == owners[key]["box"]["roughness"]
                and part["metallic"] == owners[key]["box"]["metallic"], "changed authored material")
        matrix = part["worldMatrix"]
        require(isinstance(matrix, list) and len(matrix) == 4 and all(vector(v, 4) for v in matrix)
                and all(abs(matrix[i][3]) < 1e-6 for i in range(3)) and matrix[3][3] == 1,
                "invalid source world transform")
        for start in range(0, len(part["indices"]), 3):
            points = [part["positions"][i] for i in part["indices"][start:start+3]]
            normal = part["normals"][part["indices"][start]]
            axis = max(range(3), key=lambda i: abs(normal[i]))
            sign = 1 if normal[axis] > 0 else -1
            require(abs(normal[axis]-sign) < .00001
                    and all(abs(p[axis]-sign*size[axis]/2) < .00002 for p in points),
                    "surface is not an outward original box face")
            a, b, c = points
            other = [i for i in range(3) if i != axis]
            i, j = other
            area = abs((b[i]-a[i])*(c[j]-a[j])-(b[j]-a[j])*(c[i]-a[i]))/2
            face = (key, axis, sign)
            face_areas[face] = face_areas.get(face, 0)+area
            if part["physical"]:
                expected_blockers[triangle_key([world_point(matrix, p) for p in points])] += 1
        if part["indirect"]:
            uvs += [tuple(part["uvs"][i] for i in part["indices"][start:start+3])
                    for start in range(0, len(part["indices"]), 3)]
    require(set(triangles) == set(owners) and all(n == 12 for n in triangles.values()), "incomplete box-owner surface coverage")
    for key, node in owners.items():
        size = node["box"]["size"]
        for axis in range(3):
            expected = math.prod(size[i] for i in range(3) if i != axis)
            for sign in (-1, 1):
                require(abs(face_areas.get((key, axis, sign), 0)-expected) < max(.0002, expected*.00001),
                        "incomplete original box-face area")
    numeric.check_uv_overlap(uvs)
    geometry(value["blockers"], 20_000)
    blockers = value["blockers"]
    actual_blockers = Counter(triangle_key([blockers["positions"][i] for i in blockers["indices"][start:start+3]])
                              for start in range(0, len(blockers["indices"]), 3))
    require(actual_blockers == expected_blockers, "physical blocker geometry differs from owner surfaces")
    lamps = value["lights"]
    require(isinstance(lamps, list) and len(lamps) == 6
            and len({x["id"] for x in lamps}) == 6, "expected six authored lights")
    require(all(sum(x["zone"] == zone for x in lamps) == 2 for zone in ZONES-{"outside"}), "expected two lights per floor")
    for lamp in lamps:
        require(set(lamp) == {"id", "zone", "type", "position", "target", "colour", "intensity", "radius",
                              "innerAngleDegrees", "outerAngleDegrees", "blenderEnergyWatts", "shadow"}, "invalid lamp fields")
        require(lamp["type"] == "spot" and vector(lamp["position"]) and vector(lamp["target"])
                and lamp["target"] != lamp["position"] and vector(lamp["colour"])
                and all(0 <= n <= 1 for n in lamp["colour"]), "invalid source spotlight")
        require(all(finite(lamp[k]) for k in ("intensity", "radius", "innerAngleDegrees", "outerAngleDegrees", "blenderEnergyWatts"))
                and 1 <= lamp["intensity"] <= 40000 and .1 <= lamp["radius"] <= 15
                and 0 <= lamp["innerAngleDegrees"] < lamp["outerAngleDegrees"] <= 170
                and lamp["blenderEnergyWatts"] > 0, "invalid lamp calibration")
        require(set(lamp["shadow"]) == {"enabled", "lightSize"} and lamp["shadow"]["enabled"] is True
                and finite(lamp["shadow"]["lightSize"]) and 0 <= lamp["shadow"]["lightSize"] <= .5, "invalid shadow source")
    expected = {"file": Path(TEXTURE).name, "size": [SIZE, SIZE], "format": "rgba16Float", "origin": "top-left",
                "uvOrigin": "bottom-left", "colourSpace": "scene-linear", "radianceBakedColorIncluded": True,
                "bytes": BYTE_COUNT, "sha256": digest(data)}
    require(value["atlas"] == expected, "invalid/stale atlas")
    stats = numeric.pixels(data)
    require(stats["nonblackPixels"] > 100 and stats["maximum"] > .0001, "indirect positive control is black")
    return stats


def verify(root=ROOT, directory=None):
    root = Path(root)
    pick = lambda name: Path(directory)/Path(name).name if directory else root/name
    value, data = json.loads(pick(OUTPUT).read_text()), pick(TEXTURE).read_bytes()
    stats = validate(value, data, json.loads((root/WORLD).read_text()), sha(root/WORLD))
    record = json.loads(pick(RECEIPT).read_text())
    require(record["source"] == SOURCE and record["sourceSHA256"] == sha(root/SOURCE)
            and record["sourceUnchanged"] is True
            and record["inputs"] == {name: sha(root/name) for name in INPUTS}
            and record["tools"] == {name: sha(root/name) for name in TOOLS}, "stale source/producer receipt")
    require(record["outputs"] == {OUTPUT: sha(pick(OUTPUT)), TEXTURE: sha(pick(TEXTURE))}
            and record["allocation"] == allocation(root), "stale output/allocation receipt")
    settings = record["bake"]
    require(settings["engine"] == "CYCLES" and settings["type"] == "DIFFUSE" and settings["direct"] is False and settings["indirect"] is True
            and settings["colour"] is True and settings["adaptiveSampling"] is False
            and type(settings["samples"]) is int and settings["samples"] >= 16 and settings["diffuseBounces"] >= 2
            and settings["maxBounces"] >= settings["diffuseBounces"] and settings["margin"] == 4
            and settings["activeLights"] == sorted(lamp["id"] for lamp in value["lights"])
            and settings["sunEnabled"] is False and settings["worldStrength"] == 0
            and settings["dynamicGeometryExcluded"] is True and settings["sceneLinearPixels"] is True
            and settings["imageColourSpace"] == "Linear Rec.709", "invalid actual GI settings")
    require(record["controls"]["indirect"] == stats and record["controls"]["zeroBounce"]["maximum"] == 0
            and record["controls"]["zeroBounceSettings"] == {"diffuseBounces": 0, "maxBounces": 0,
                                                            "direct": False, "indirect": True, "colour": True},
            "indirect/zero-bounce control failed")
    return value, record
