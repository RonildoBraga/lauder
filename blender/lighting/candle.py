"""Checked source links and portable data for the bounded room-lighting experiment."""
import hashlib
import itertools
import json
import math
from pathlib import Path

from lighting.profile import finite, srgb, vector

SOURCE = "blender/levels/house/house.blend"
OUTPUT = "apple/sources/content/candle-pilot.json"
RECEIPT = "blender/levels/house/candle-pilot-manifest.json"
TOOL = "blender/lighting/candle.py"
ROOM = "lighting.pilot.room"
CANDLES = ["lighting.candle.0", "lighting.candle.1"]
LINKS = {"version": 1, "room": ROOM, "doorway": "house-entrance", "candles": CANDLES}
TOOLS = [TOOL, "blender/lighting/profile.py", "blender/levels/house/export.py"]


def require(condition, reason):
    if not condition:
        raise ValueError("Candle pilot: " + reason)


def canonical(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode()


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def validate(value, world=None):
    require(isinstance(value, dict) and set(value) == {"version", "id", "room", "doorway", "candles"}
            and type(value["version"]) is int and value["version"] == 1
            and value["id"] == "candle-house-pilot", "unsupported data")
    room = value["room"]
    require(isinstance(room, dict) and set(room) == {"id", "level", "bounds"}
            and room["id"] == "workshop" and type(room["level"]) is int and room["level"] == 0,
            "unsupported room")
    bounds = room["bounds"]
    require(isinstance(bounds, dict) and set(bounds) == {"minimum", "maximum"}
            and all(vector(bounds[k]) for k in bounds)
            and all(a < b for a, b in zip(bounds["minimum"], bounds["maximum"])), "invalid room bounds")
    require(value["doorway"] == LINKS["doorway"], "unsupported exterior portal")
    candles = value["candles"]
    require(isinstance(candles, list) and len(candles) == 2
            and all(isinstance(c, dict) for c in candles)
            and [c.get("id") for c in candles] == CANDLES, "expected two stable candle identities")
    for candle in candles:
        require(set(candle) == {"id", "position", "colour", "energy", "radius"}, "invalid candle fields")
        require(vector(candle["position"])
                and all(a < p < b for a, p, b in zip(bounds["minimum"], candle["position"], bounds["maximum"])),
                "candle must be within its room")
        require(vector(candle["colour"]) and all(0 <= c <= 1 for c in candle["colour"]), "invalid candle colour")
        require(finite(candle["energy"]) and 0 < candle["energy"] <= 200, "invalid candle energy")
        require(finite(candle["radius"]) and .1 <= candle["radius"] <= 10, "invalid candle radius")
    if world is not None:
        layout = world["layout"]
        doors = [door for door in layout["doorways"] if door["name"] == value["doorway"]]
        require(len(doors) == 1 and set(doors[0]["spaces"]) == {"outdoors", room["id"]}, "missing exterior room portal")
        axis = 2 if doors[0]["alongX"] else 0
        coordinate = doors[0]["centre"][1 if doors[0]["alongX"] else 0]
        require(min(abs(coordinate - bounds[edge][axis]) for edge in ("minimum", "maximum")) < .01,
                "door must lie on room edge")
        floors = [floor for floor in layout["levels"] if floor["id"] == room["level"]]
        require(len(floors) == 1 and abs(floors[0]["elevation"] - bounds["minimum"][1]) < .00001,
                "room must start on its authored floor")
        volumes = [volume for volume in layout["interiorVolumes"] if volume["level"] == room["level"]]
        require(any(v["bounds"][0] <= bounds["minimum"][0] < bounds["maximum"][0] <= v["bounds"][2]
                    and v["bounds"][1] <= bounds["minimum"][2] < bounds["maximum"][2] <= v["bounds"][3]
                    for v in volumes), "room lies outside current building interior")
    return value


def _visible(scene, obj):
    require(not obj.hide_render and not obj.hide_viewport and not obj.hide_get() and obj.visible_get(),
            "hidden candle source")
    def visit(collection, inherited=False):
        hidden = inherited or collection.hide_render or collection.hide_viewport
        if obj.name in collection.objects:
            require(not hidden, "hidden candle collection")
        for child in collection.children:
            visit(child, hidden)
    visit(scene.collection)


def read_blender(scene, basis=None):
    """Read saved helpers without saving, making objects visible or altering the scene."""
    from mathutils import Matrix, Vector
    if basis is None:
        basis = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    helpers = [obj for obj in scene.objects if obj.get("ld_kind") in {"pilot-light", "pilot-zone"}]
    if "ld_candle_pilot" not in scene:
        require(not helpers, "source links are missing")
        return None
    try:
        links = json.loads(scene["ld_candle_pilot"])
    except (TypeError, ValueError) as error:
        raise ValueError("Candle pilot: invalid source links") from error
    require(links == LINKS and type(links["version"]) is int, "invalid source links")
    objects = {obj.get("ld_id"): obj for obj in helpers}
    require(len(helpers) == len(objects) == 3 and set(objects) == {ROOM, *CANDLES}, "missing, duplicate or extra helper")
    for obj in helpers:
        require(obj.parent is None and not obj.constraints and not obj.modifiers
                and all(abs(v - 1) < .000001 for v in obj.scale)
                and all(math.isfinite(v) for row in obj.matrix_basis for v in row), "unsupported helper transform")
    room = objects[ROOM]
    require(room.type == "MESH" and room.get("ld_kind") == "pilot-zone"
            and room.get("ld_room_id") == "workshop" and type(room.get("ld_level")) is int
            and room["ld_level"] == 0 and room.hide_render, "expected hidden room marker mesh")
    mesh = room.data
    require(len(mesh.vertices) == 8 and len(mesh.polygons) == 6 and all(len(p.vertices) == 4 for p in mesh.polygons),
            "room marker must be an eight-corner box")
    # This marker may be isolated from the viewport. Its unparented local matrix
    # owns the authored transform without relying on an evaluated visibility cache.
    points = [basis @ (room.matrix_basis @ vertex.co) for vertex in mesh.vertices]
    low = [min(p[a] for p in points) for a in range(3)]
    high = [max(p[a] for p in points) for a in range(3)]
    corners = {tuple(0 if abs(p[a] - low[a]) < .00001 else 1 if abs(p[a] - high[a]) < .00001 else -1
                     for a in range(3)) for p in points}
    require(corners == set(itertools.product((0, 1), repeat=3)), "room marker must remain axis aligned")
    planes = set()
    for polygon in mesh.polygons:
        require(len(set(polygon.vertices)) == 4, "degenerate room marker face")
        constant = [(axis, side) for axis in range(3) for side, edge in enumerate((low[axis], high[axis]))
                    if all(abs(points[index][axis] - edge) < .00001 for index in polygon.vertices)]
        require(len(constant) == 1, "nonplanar room marker face")
        planes.add(constant[0])
    require(len(planes) == 6, "missing or duplicate room marker face")
    rounded = lambda values: [round(float(v), 6) for v in values]
    result = {"version": 1, "id": "candle-house-pilot", "room": {
        "id": room["ld_room_id"], "level": room["ld_level"],
        "bounds": {"minimum": rounded(low), "maximum": rounded(high)}},
        "doorway": links["doorway"], "candles": []}
    for identity in CANDLES:
        obj = objects[identity]
        require(obj.type == "LIGHT" and obj.get("ld_kind") == "pilot-light" and obj.data.type == "POINT",
                "expected tagged POINT candle")
        _visible(scene, obj)
        require(obj.data.use_custom_distance and obj.data.use_shadow is False, "candle requires explicit radius and no shadows")
        result["candles"].append({"id": identity, "position": rounded(basis @ obj.matrix_basis.translation),
                                  "colour": [float(format(srgb(v), ".9g")) for v in obj.data.color],
                                  "energy": float(format(obj.data.energy, ".9g")),
                                  "radius": float(format(obj.data.cutoff_distance, ".9g"))})
    return validate(result)


def prepare_publish(root, value, world):
    """Reject invalid/aliased auxiliary output before the caller writes any export."""
    root = Path(root)
    validate(value, world)
    for name in (OUTPUT, RECEIPT):
        path = root / name
        require(not path.is_symlink() and path.resolve() == root.resolve() / name
                and (not path.exists() or path.stat().st_nlink == 1), "refuse aliased generated output")


def publish(root, value, world):
    root = Path(root)
    prepare_publish(root, value, world)
    (root / OUTPUT).write_bytes(canonical(value))
    record = {"version": 1, "source": SOURCE, "sourceSHA256": sha(root / SOURCE),
              "output": OUTPUT, "outputSHA256": sha(root / OUTPUT),
              "tools": {name: sha(root / name) for name in TOOLS}, "readFromSavedObjects": True}
    (root / RECEIPT).write_bytes(canonical(record))


def verify(root):
    root = Path(root)
    value = validate(json.loads((root / OUTPUT).read_text()), json.loads((root / "apple/sources/content/house-level.json").read_text()))
    record = json.loads((root / RECEIPT).read_text())
    require(record == {"version": 1, "source": SOURCE, "sourceSHA256": sha(root / SOURCE),
                       "output": OUTPUT, "outputSHA256": sha(root / OUTPUT),
                       "tools": {name: sha(root / name) for name in TOOLS}, "readFromSavedObjects": True}, "stale source/export receipt")
    return value
