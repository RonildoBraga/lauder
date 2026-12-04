"""Portable schema/provenance checks for the bounded Blender-authored house."""
import hashlib
import json
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "blender"))
from lighting.profile import PROFILE_TOOL, validate_profile
SOURCE = "blender/levels/house/house.blend"
OUTPUT = "apple/sources/content/house-level.json"
TOOLS = ["blender/levels/house/" + name for name in ("build.py", "export.py", "level.py", "shell.py", "wall_shell.py")]
TOOLS += ["blender/scripts/privacy.py", PROFILE_TOOL]
LEVELS = {-1, 0, 1}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def canonical(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode()


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def vector(value, count):
    require(isinstance(value, list) and len(value) == count
            and all(type(n) in (float, int) and math.isfinite(n) and abs(n) <= 4096 for n in value),
            "Invalid bounded finite vector")


def rect(value):
    vector(value, 4)
    require(value[0] < value[2] and value[1] < value[3], "Empty or inverted rectangle")


def contains_rect(outer, inner):
    return outer[0] <= inner[0] and outer[1] <= inner[1] and outer[2] >= inner[2] and outer[3] >= inner[3]


def bounds(value):
    vector(value["minimum"], 3)
    vector(value["maximum"], 3)
    require(all(a < b for a, b in zip(value["minimum"], value["maximum"])), "Empty 3D bounds")


def section(value):
    bounds(value)
    require(value["levels"] and value["levels"] == sorted(set(value["levels"]))
            and all(type(n) in (float, int) and math.isfinite(n) for n in value["levels"]), "Invalid section levels")
    for item in value["occluders"]:
        bounds(item)


def validate(data):
    require(set(data) == {"version", "id", "layout", "presentation", "lighting"}
            and data["version"] == 2 and data["id"] == "house", "Unsupported world schema")
    validate_profile(data["lighting"])
    layout = data["layout"]
    expected = {"siteBounds", "buildingBounds", "interiorVolumes", "anchors", "areas", "anchorLevels",
                "levels", "stairs", "encounters", "gate", "doorways", "spaces"}
    require(set(layout) == expected, "Unexpected layout fields")
    for key in ("siteBounds", "buildingBounds"):
        rect(layout[key])
    site=layout["siteBounds"]
    require(contains_rect(site,layout["buildingBounds"]), "Building outside site")
    require(set(layout["anchors"]) == {"heroSpawn", "firstEntry", "secondEntry", "healingPosition", "suppliesPosition",
                                      "exitPosition", "shortcutControl"}, "Missing mission anchor")
    require(set(layout["areas"]) == {"healingArea", "suppliesArea", "shortcutOpening", "exitArea"}, "Missing mission area")
    for value in layout["anchors"].values():
        vector(value, 2)
        require(site[0] <= value[0] <= site[2] and site[1] <= value[1] <= site[3], "Anchor outside site")
    for value in layout["areas"].values():
        rect(value)
        require(contains_rect(site,value), "Interaction area outside site")
    require(set(layout["anchorLevels"]) == {"healing", "supplies", "exit"}
            and set(layout["anchorLevels"].values()) <= {item["id"] for item in layout["levels"]}, "Invalid mission anchor level")
    declared = {item["id"] for item in layout["levels"]}
    require(0 in declared and declared <= LEVELS and len(declared) == len(layout["levels"]), "Invalid declared floor identities")
    for level in layout["levels"]:
        require(type(level["elevation"]) in (int, float) and math.isfinite(level["elevation"])
                and abs(level["elevation"]) <= 128, "Invalid elevation")
        require(level["floors"] and level["walls"], "Empty floor/wall collection")
        for floor in level["floors"]:
            rect(floor)
            require(contains_rect(site,floor), "Floor patch outside site")
        for wall in level["walls"]:
            validate_wall(wall)
    levels = {item["id"]:item for item in layout["levels"]}
    elevations = [levels[key]["elevation"] for key in sorted(levels)]
    require(all(a < b for a,b in zip(elevations,elevations[1:])), "Floor elevations must be ordered and distinct")
    for pickup in ("healing", "supplies"):
        point, area = layout["anchors"][pickup+"Position"], layout["areas"][pickup+"Area"]
        require(area[0] <= point[0] <= area[2] and area[1] <= point[1] <= area[3],
                "Pickup anchor must be inside its own area")
        require(any(floor[0] <= area[0] and floor[1] <= area[1]
                    and floor[2] >= area[2] and floor[3] >= area[3]
                    for floor in levels[layout["anchorLevels"][pickup]]["floors"]),
                "Pickup area must be supported by its declared floor")
    validate_wall(layout["gate"])
    require(0 < len(layout["interiorVolumes"]) <= 64
            and {v["level"] for v in layout["interiorVolumes"]} == declared,
            "Each house floor needs an interior volume")
    for volume in layout["interiorVolumes"]:
        require(volume["level"] in declared, "Invalid interior level")
        rect(volume["bounds"])
        require(contains_rect(site,volume["bounds"]), "Interior volume outside site")
    stairs = layout["stairs"]
    require([s["id"] for s in stairs] == list(range(len(stairs))), "Invalid stair identities")
    for stair in stairs:
        vector(stair["start"], 2)
        vector(stair["end"], 2)
        require(stair["from"] in declared and stair["to"] in declared and stair["from"] != stair["to"], "Invalid stair level link")
        require(stair["start"][0] == stair["end"][0]
                and abs(stair["start"][1] - stair["end"][1]) > 0.1
                and stair["width"] > 0.8, "Only nonempty Z-aligned stairs are supported")
        levels = {item["id"]:item for item in layout["levels"]}
        higher = max((levels[stair["from"]], levels[stair["to"]]), key=lambda item:item["elevation"])
        hole = [stair["start"][0]-stair["width"]/2, min(stair["start"][1],stair["end"][1]),
                stair["start"][0]+stair["width"]/2, max(stair["start"][1],stair["end"][1])]
        require(all(min(f[2],hole[2])-max(f[0],hole[0]) <= 0.00001
                    or min(f[3],hole[3])-max(f[1],hole[1]) <= 0.00001 for f in higher["floors"]),
                "Stair opening intersects its higher floor")
    spaces = layout["spaces"]
    require(spaces and len(set(spaces)) == len(spaces) and "outdoors" in spaces
            and all(type(s) is str and s for s in spaces), "Invalid room identities")
    names = set()
    for door in layout["doorways"]:
        vector(door["centre"], 2)
        require(type(door["alongX"]) is bool and door["width"] > 0.8, "Invalid doorway geometry")
        require(door["name"] and door["name"] not in names, "Duplicate doorway identity")
        require(len(door["spaces"]) == len(set(door["spaces"])) == 2
                and set(door["spaces"]) <= set(spaces), "Dangling room link")
        names.add(door["name"])
    encounters = layout["encounters"]
    require(len({e["id"] for e in encounters}) == len(encounters), "Duplicate encounter identity")
    for encounter in encounters:
        vector(encounter["home"], 2)
        rect(encounter["activation"])
        require(encounter["level"] in declared and encounter["leash"] > 0
                and encounter["firstAttack"] in ("sweep", "thrust"), "Invalid encounter metadata")
    presentation = data["presentation"]
    require(set(presentation) == {"environment", "stage"}, "Invalid presentation domains")
    env, stage = presentation["environment"], presentation["stage"]
    for domain in (env, stage):
        validate_nodes(domain["nodes"])
    env_ids = {node["id"] for node in env["nodes"]}
    stage_ids = {node["id"] for node in stage["nodes"]}
    require(env["roof"] in env_ids, "Missing environment group")
    for key, id_key in (("floors", "level"), ("walls", "level"), ("stairs", "id")):
        require(len({item[id_key] for item in env[key]}) == len(env[key]), "Duplicate visibility owner")
        for item in env[key]:
            require(item["node"] in env_ids, "Missing visibility owner")
    require(set(env["site"]) <= env_ids, "Missing site owner")
    for item in env["contexts"]:
        require(item["node"] in env_ids, "Missing indoor owner")
        bounds(item)
    for item in env["wallTops"]:
        require(item["node"] in env_ids, "Missing wall-top owner")
        bounds(item)
        section(item["cut"])
    section(env["section"]["definition"])
    vector(env["section"]["capColour"], 3)
    owner_ids = [piece["node"] for piece in env["section"]["pieces"]]
    require(len(set(owner_ids)) == len(owner_ids), "Duplicate section owner")
    for piece in env["section"]["pieces"]:
        require(piece["node"] in env_ids and piece["role"] in ("exterior", "interior", "crossing", "opening"), "Invalid section ownership")
        bounds(piece)
        if piece["role"] in ("opening", "crossing"):
            require_unrotated_owner(env["nodes"], piece["node"])
    env_nodes = {node["id"]: node for node in env["nodes"]}
    structural = {env["roof"]} | {i["node"] for key in ("floors", "walls", "stairs") for i in env[key]}
    for identity in (n["id"] for n in env["nodes"] if n.get("box") is not None):
        owners, groups, site = 0, False, False
        ancestor = identity
        while ancestor is not None:
            owners += ancestor in owner_ids
            groups |= ancestor in structural
            site |= ancestor in env["site"]
            ancestor = env_nodes[ancestor]["parent"]
        require(owners <= 1 and (not groups or site or
                (owners == 1 and isinstance(env_nodes[identity].get('spriteID'),str)
                 and bool(env_nodes[identity]['spriteID']))),
                "Sprite structural box needs unique section ownership: " + identity)
    for opening in env["openings"]:
        require(set(opening.values()) <= env_ids, "Missing opening source")
    require(set(stage["bindings"].values()) <= stage_ids and set(stage["doorways"]) <= stage_ids
            and set(stage["spriteRoots"]) <= stage_ids, "Missing stage binding")
    require_unrotated_owner(stage["nodes"], stage["bindings"]["shortcutDoor"])
    for item in stage["cleared"]:
        require(item["node"] in stage_ids and item["encounter"] in {e["id"] for e in encounters}, "Missing cleared-enemy binding")
    return {"version": 2, "levels": len(layout["levels"]), "stairs": len(stairs),
            "visualNodes": len(env["nodes"]) + len(stage["nodes"])}


def validate_wall(wall):
    rect(wall["bounds"])
    require(type(wall["height"]) in (int, float) and math.isfinite(wall["height"]) and 0 < wall["height"] <= 128
            and wall["role"] in ("shell", "partition", "perimeter"), "Invalid wall")


def require_unrotated_owner(nodes, identity):
    index = {node["id"]: node for node in nodes}
    rotation = [0, 0, 0, 1]
    while identity is not None:
        node = index[identity]
        ax, ay, az, aw = node["rotation"]
        bx, by, bz, bw = rotation
        rotation = [aw*bx+ax*bw+ay*bz-az*by, aw*by-ax*bz+ay*bw+az*bx,
                    aw*bz+ax*by-ay*bx+az*bw, aw*bw-ax*bx-ay*by-az*bz]
        identity = node["parent"]
    length = math.sqrt(sum(value*value for value in rotation))
    rotation = [value/length for value in rotation]
    require(math.sqrt(sum(value*value for value in rotation[:3])) <= 0.00001
            and abs(abs(rotation[3])-1) <= 0.00001, "Clipping owner must remain globally unrotated")


def validate_nodes(nodes):
    require(nodes and len({n["id"] for n in nodes}) == len(nodes)
            and all(type(n["id"]) is str and n["id"] for n in nodes), "Duplicate/missing visual ID")
    index = {n["id"]: n for n in nodes}
    orders = set()
    sprite_ids = []
    for node in nodes:
        require(set(node) == {"id", "name", "parent", "order", "position", "rotation", "enabled", "box", "spriteID"}, "Unexpected node fields")
        vector(node["position"], 3)
        vector(node["rotation"], 4)
        require(abs(sum(x*x for x in node["rotation"]) - 1) < 0.0001, "Nonunit node rotation")
        require(type(node["order"]) is int and node["order"] >= 0 and type(node["enabled"]) is bool, "Invalid node state/order")
        key = (node["parent"], node["order"])
        require(key not in orders, "Duplicate sibling order")
        orders.add(key)
        visited = {node["id"]}
        parent = node["parent"]
        while parent is not None:
            require(parent in index and parent not in visited, "Dangling or cyclic visual parent")
            visited.add(parent)
            parent = index[parent]["parent"]
        if node["spriteID"] is not None:
            require(type(node["spriteID"]) is str and node["spriteID"], "Invalid sprite identity")
            sprite_ids.append(node["spriteID"])
        if node["box"] is not None:
            box = node["box"]
            require(set(box) == {"size", "colour", "unlit", "roughness", "metallic"}, "Unexpected box fields")
            vector(box["size"], 3)
            vector(box["colour"], 3)
            require(all(x > 0 for x in box["size"]) and all(0 <= x <= 1 for x in box["colour"])
                    and type(box["unlit"]) is bool and 0 <= box["roughness"] <= 1
                    and 0 <= box["metallic"] <= 1, "Invalid box material/size")
    require(len(set(sprite_ids)) == len(sprite_ids), "Duplicate sprite capture identity")


def verify(root=ROOT):
    root = Path(root)
    source, output = root / SOURCE, root / OUTPUT
    manifest = json.loads((root / "blender/levels/house/manifest.json").read_text())
    require(manifest["version"] == 1 and manifest["source"] == SOURCE and manifest["output"] == OUTPUT, "Invalid level receipt")
    require(source.is_file() and not source.read_bytes().startswith(b"version https://git-lfs.github.com/spec"), "Missing authored Blender source")
    require(sha(source) == manifest["sourceSHA256"] and sha(output) == manifest["outputSHA256"], "Stale level export/source fingerprint")
    require(manifest["tools"] == {name: sha(root / name) for name in TOOLS}, "Level exporter tool drift")
    payload = output.read_bytes()
    data = json.loads(payload)
    require(payload == canonical(data), "Noncanonical level export")
    proof = validate(data)
    require(manifest["geometryReadFromSavedObjects"] is True
            and manifest["openArtistSceneTouched"] is False, "Missing saved-object export evidence")
    return {**proof, "sourceSHA256": manifest["sourceSHA256"], "outputSHA256": manifest["outputSHA256"]}
