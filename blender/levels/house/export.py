"""Export actual saved Blender meshes/semantic markers. Run in a separate background Blender."""
import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from level import ROOT, SOURCE, OUTPUT, TOOLS, canonical, require, sha, validate
from lighting.candle import (OUTPUT as CANDLE_OUTPUT, read_blender as read_candles,
                             publish as publish_candles, prepare_publish as prepare_candles,
                             validate as validate_candles)
from lighting.profile import read_blender

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
_principled_defaults = None


def number(value, spatial=True):
    # Authored spatial data is a deterministic micrometre grid. Quaternion/material
    # channels retain Float32 precision rather than introducing an angular quantization.
    return round(float(value), 6) if spatial else float(format(float(value), ".9g"))


def values(vector, spatial=True):
    return [number(x, spatial) for x in vector]


def socket_value(socket):
    value = socket.default_value
    return value if isinstance(value, (int, float, bool, str)) else tuple(value)


def require_primitive_shader(shader):
    global _principled_defaults
    if _principled_defaults is None:
        reference = bpy.data.materials.new("Temporary opaque export contract")
        try:
            reference.use_nodes = True
            node = reference.node_tree.nodes.get("Principled BSDF")
            _principled_defaults = {socket.name: socket_value(socket) for socket in node.inputs}
        finally:
            bpy.data.materials.remove(reference)
    mapped = {"Base Color", "Roughness", "Metallic"}
    require({s.name for s in shader.inputs} == set(_principled_defaults), "Unsupported Principled shader version")
    for socket in shader.inputs:
        if socket.name not in mapped:
            require(socket_value(socket) == _principled_defaults[socket.name],
                    "Unsupported primitive shader input: " + socket.name)


def material(obj):
    require(len(obj.material_slots) == 1 and obj.material_slots[0].material is not None, "One explicit material is required: " + obj.name)
    mat = obj.material_slots[0].material
    require(mat.use_nodes, "Material must use supported shader nodes")
    unlit = bool(mat.get("ld_unlit", False))
    shader = next((n for n in mat.node_tree.nodes if n.type == ("EMISSION" if unlit else "BSDF_PRINCIPLED")), None)
    require(shader is not None, "Missing primitive material shader")
    output = next((n for n in mat.node_tree.nodes if n.type == "OUTPUT_MATERIAL"), None)
    require(len(mat.node_tree.nodes) == 2 and output is not None
            and len(output.inputs["Surface"].links) == 1
            and output.inputs["Surface"].links[0].from_node == shader
            and not any(socket.is_linked for socket in shader.inputs), "Only the explicit primitive material shader is supported")
    require(abs(shader.inputs["Strength"].default_value - 1) < 1e-6 if unlit
            else abs(shader.inputs["Alpha"].default_value - 1) < 1e-6, "Unsupported emission strength or alpha")
    if not unlit:
        require_primitive_shader(shader)
    socket = shader.inputs["Color" if unlit else "Base Color"]
    require(not socket.is_linked and abs(socket.default_value[3] - 1) < 1e-6, "Textured/translucent materials are not in this export contract")
    def srgb(x):
        return 12.92*x if x <= 0.0031308 else 1.055*x**(1/2.4)-0.055
    return {"colour": [number(srgb(x), False) for x in socket.default_value[:3]], "unlit": unlit,
            "roughness": 1.0 if unlit else number(shader.inputs["Roughness"].default_value, False),
            "metallic": 0.0 if unlit else number(shader.inputs["Metallic"].default_value, False)}


def check_transform(obj):
    source = obj
    while source is not None:
        require(all(abs(n - 1) < 1e-6 for n in source.scale), "Apply positive scale before export: " + source.name)
        source = source.parent
    _, q, scale = obj.matrix_world.decompose()
    require(all(abs(n - 1) < 0.00001 for n in scale), "Shear/nonunit scale is unsupported")
    rotation = q.to_matrix().to_4x4()
    rotation.translation = obj.matrix_world.translation
    require(max(abs(rotation[r][c] - obj.matrix_world[r][c]) for r in range(4) for c in range(4)) < 0.00002,
            "Shear/reflection is unsupported")


def mesh_box(obj):
    require(obj.type == "MESH", "Expected a real editable box mesh: " + obj.name)
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    require(len(mesh.vertices) == 8 and len(mesh.polygons) == 6 and all(len(p.vertices) == 4 for p in mesh.polygons),
            "Only exact eight-corner box meshes are supported: " + obj.name)
    points = [C.to_3x3() @ v.co for v in mesh.vertices]
    low = Vector([min(p[a] for p in points) for a in range(3)])
    high = Vector([max(p[a] for p in points) for a in range(3)])
    require(all(high[a] - low[a] > 0.000001 for a in range(3)), "Empty mesh box")
    corners = set()
    for point in points:
        key = tuple(0 if abs(point[a] - low[a]) < 0.00001 else 1 if abs(point[a] - high[a]) < 0.00001 else -1 for a in range(3))
        require(-1 not in key, "Nonrectangular box mesh")
        corners.add(key)
    require(len(corners) == 8, "Duplicate or missing mesh corner")
    planes = set()
    for polygon in mesh.polygons:
        require(len(set(polygon.vertices)) == 4, "Degenerate box face")
        constant = [(axis,side) for axis in range(3) for side,edge in enumerate((low[axis],high[axis]))
                    if all(abs(points[i][axis]-edge) < 0.00001 for i in polygon.vertices)]
        require(len(constant) == 1, "Nonplanar box face")
        planes.add(constant[0])
    require(len(planes) == 6, "Missing or duplicate box face")
    return low, high


def world_bounds(obj, aligned=False):
    check_transform(obj)
    sources = [obj] if obj.type == "MESH" else [o for o in obj.children_recursive if o.type == "MESH" and o.get("ld_kind") == "visual"]
    require(sources, "No actual geometry for authored bound")
    points = []
    for source in sources:
        check_transform(source)
        mesh_box(source)
        mesh = source.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        points += [C @ (source.matrix_world @ v.co) for v in mesh.vertices]
    low = [min(p[a] for p in points) for a in range(3)]
    high = [max(p[a] for p in points) for a in range(3)]
    if aligned:
        require(all(all(min(abs(p[a]-low[a]), abs(p[a]-high[a])) < 0.00002 for a in range(3)) for p in points),
                "Collision/volume boxes must remain axis aligned")
    return low, high


def geometry_matrix(obj):
    check_transform(obj)
    matrix = C @ obj.matrix_world @ C
    if obj.type == "MESH":
        low, high = mesh_box(obj)
        matrix = matrix @ Matrix.Translation((low + high) / 2)
    return matrix


def visual_nodes(objects, domain):
    result = []
    selected = [o for o in objects.values() if o.get("ld_kind") == "visual" and o.get("ld_domain") == domain]
    indices = [int(o["ld_index"]) for o in selected]
    require(len(set(indices)) == len(indices), "Duplicate visual list order")
    for obj in sorted(selected, key=lambda o: int(o["ld_index"])):
        parent = obj.parent
        while parent is not None and parent.get("ld_kind") != "visual":
            parent = parent.parent
        require(parent is None or parent.get("ld_domain") == domain, "Cross-domain visual parent")
        matrix = geometry_matrix(obj)
        if parent is not None:
            matrix = geometry_matrix(parent).inverted() @ matrix
        position, rotation, scale = matrix.decompose()
        require(all(abs(n - 1) < 0.00002 for n in scale), "Nonunit exported node scale")
        rotation.normalize()
        if rotation.w < 0:
            rotation.negate()
        box = None
        if obj.type == "MESH":
            low, high = mesh_box(obj)
            box = {"size": values(high-low), **material(obj)}
        else:
            require(obj.type == "EMPTY", "Only visual groups and box meshes are supported")
        result.append({"id": obj["ld_runtime_id"], "name": obj["ld_name"],
                       "parent": parent["ld_runtime_id"] if parent else None,
                       "order": int(obj["ld_order"]), "position": values(position),
                       "rotation": values([rotation.x, rotation.y, rotation.z, rotation.w], False),
                       "enabled": not obj.hide_render, "box": box,
                       "spriteID": obj.get("ld_sprite_id")})
    return result


@contextmanager
def complete_scene():
    """Evaluate saved geometry independently of reversible editor isolation flags."""
    layer = bpy.context.view_layer
    def descendants(item):
        for child in item.children:
            yield child
            yield from descendants(child)
    collections = [(item, item.hide_viewport) for item in descendants(bpy.context.scene.collection)]
    layer_collections = [(item, item.exclude, item.hide_viewport) for item in descendants(layer.layer_collection)]
    objects = [(obj, obj.hide_viewport) for obj in bpy.context.scene.objects]
    hidden_objects = []
    try:
        for item, _ in collections:
            item.hide_viewport = False
        for item, _, _ in layer_collections:
            item.exclude = False
            item.hide_viewport = False
        for obj, _ in objects:
            obj.hide_viewport = False
        layer.update()
        hidden_objects = [(obj, obj.hide_get(view_layer=layer)) for obj in layer.objects]
        for obj, _ in hidden_objects:
            obj.hide_set(False, view_layer=layer)
        layer.update()
        yield
    finally:
        for obj, hidden in hidden_objects:
            obj.hide_set(hidden, view_layer=layer)
        for obj, hidden in objects:
            obj.hide_viewport = hidden
        for item, excluded, hidden in layer_collections:
            item.exclude = excluded
            item.hide_viewport = hidden
        for item, hidden in collections:
            item.hide_viewport = hidden
        layer.update()


def read_scene():
    lighting = read_blender(bpy.context.scene, C)
    candles = read_candles(bpy.context.scene, C)
    with complete_scene():
        data = read_complete_scene(lighting)
        if candles is not None:
            validate_candles(candles, data)
        return data


def read_complete_scene(lighting):
    from shell import validate_current, RECEIPT
    if Path(bpy.data.filepath).resolve() == (ROOT / SOURCE).resolve():
        require(RECEIPT in bpy.context.scene, "Canonical house requires explicit shell migration")
    validate_current(bpy.context.scene)
    scene = bpy.context.scene
    require(scene.get("ld_world_version") == 2 and scene.get("ld_world_id") == "house", "Not an authored house level")
    objects = {}
    for obj in scene.objects:
        identity = obj.get("ld_id")
        require(type(identity) is str and identity and identity not in objects, "Missing or duplicate stable Blender ID")
        objects[identity] = obj
    template = json.loads(scene["ld_structure"])
    geometry_keys = {"siteBounds", "buildingBounds", "bounds", "elevation", "height", "width",
                     "start", "end", "home", "activation", "centre", "minimum", "maximum", "capColour", "storey"}
    def check_structure(value, key=None):
        if key in geometry_keys:
            require(isinstance(value, dict) and set(value) == {"$object", "value"}, "Geometry must reference an actual authored object")
        if isinstance(value, dict):
            if "$object" in value or "$nodes" in value:
                return
            for name, item in value.items():
                if key in ("anchors", "areas"):
                    require(isinstance(item, dict) and "$object" in item, "Mission geometry must reference a marker")
                check_structure(item, name)
        elif isinstance(value, list):
            for item in value:
                if key == "levels":
                    require(isinstance(item, dict), "Cut planes must reference actual authored markers")
                if key == "floors" and isinstance(item, dict) and "node" not in item:
                    require("$object" in item, "Floor geometry must reference an actual marker")
                check_structure(item)
    check_structure(template)
    def resolve(item):
        if isinstance(item, list):
            return [resolve(value) for value in item]
        if not isinstance(item, dict):
            return item
        if "$nodes" in item:
            require(set(item) == {"$nodes"}, "Invalid visual list marker")
            return visual_nodes(objects, item["$nodes"])
        if "$object" not in item:
            return {key: resolve(value) for key, value in item.items()}
        require(set(item) == {"$object", "value"} and item["$object"] in objects, "Dangling semantic marker")
        obj, component = objects[item["$object"]], item["value"]
        check_transform(obj)
        if component in ("point", "elevation"):
            p = C @ obj.matrix_world.translation
            return values([p.x, p.z]) if component == "point" else number(p.y)
        if component == "colour":
            return material(obj)["colour"]
        low, high = world_bounds(obj, aligned=component in ("rect", "height", "widthX", "widthZ"))
        if component == "rect": return values([low[0], low[2], high[0], high[2]])
        if component == "height": return number(high[1] - low[1])
        if component == "widthX": return number(high[0] - low[0])
        if component == "widthZ": return number(high[2] - low[2])
        if component == "minimum": return values(low)
        if component == "maximum": return values(high)
        raise ValueError("Unsupported semantic marker component")
    data = resolve(template)
    require("lighting" not in data, "Lighting must come from actual SUN objects, not source structure numbers")
    data["lighting"] = lighting
    # Validate declared mission fields/levels before indexing them for source-height checks.
    validate(data)
    # Clipping bounds are authored in these owners' world-aligned frames. Rotated roofs
    # and ramps remain supported; opening/crossing owners cannot rotate those bounds.
    clip_ids = [("environment", item["node"]) for item in data["presentation"]["environment"]["section"]["pieces"]
                if item["role"] in ("opening", "crossing")]
    clip_ids.append(("stage", data["presentation"]["stage"]["bindings"]["shortcutDoor"]))
    for domain, identity in clip_ids:
        obj = objects["visual."+domain+"."+identity]
        rotation = geometry_matrix(obj).to_quaternion().normalized()
        require(Vector((rotation.x,rotation.y,rotation.z)).length <= 0.00001 and abs(abs(rotation.w)-1) <= 0.00001,
                "Clipping owner must remain globally unrotated: " + identity)
    elevations = {item["id"]: item["elevation"] for item in data["layout"]["levels"]}
    for pickup in ("healing", "supplies"):
        expected = elevations[data["layout"]["anchorLevels"][pickup]]
        anchor = objects[template["layout"]["anchors"][pickup+"Position"]["$object"]]
        area = objects[template["layout"]["areas"][pickup+"Area"]["$object"]]
        require(abs((C @ anchor.matrix_world.translation).y - expected) < 0.00002,
                "Pickup anchor must meet its declared floor: " + pickup)
        low, _ = world_bounds(area, aligned=True)
        require(abs(low[1] - expected) < 0.00002,
                "Pickup area must meet its declared floor: " + pickup)
        rectangle = data["layout"]["areas"][pickup+"Area"]
        roles = ("healingAvailable", "healingSpent") if pickup == "healing" else ("suppliesAvailable", "suppliesRecovered")
        for role in roles:
            visual = objects["visual.stage."+data["presentation"]["stage"]["bindings"][role]]
            low, high = world_bounds(visual)
            require(abs(low[1] - expected) < 0.00002
                    and low[0] >= rectangle[0] - 0.00002 and high[0] <= rectangle[2] + 0.00002
                    and low[2] >= rectangle[1] - 0.00002 and high[2] <= rectangle[3] + 0.00002,
                    "Pickup visual must meet its own floor and area: " + role)
    for authored, result in zip(template["layout"]["levels"], data["layout"]["levels"]):
        for wall in authored["walls"]:
            low, _ = world_bounds(objects[wall["bounds"]["$object"]], aligned=True)
            require(abs(low[1] - result["elevation"]) < 0.00002, "Walls must start at their authored floor elevation")
    for authored, result in zip(template["layout"]["stairs"], data["layout"]["stairs"]):
        for endpoint, level in (("start", "from"), ("end", "to")):
            point = C @ objects[authored[endpoint]["$object"]].matrix_world.translation
            require(abs(point.y - elevations[result[level]]) < 0.00002, "Stair endpoint must meet its linked floor")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / SOURCE)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    require(bpy.app.background, "Use separate headless Blender; never run in the open artist scene")
    source = args.source.resolve()
    require(source.is_file(), "Saved level source is missing")
    output = ROOT / OUTPUT if args.publish else args.output
    require(output is not None, "Supply --output for a scratch export or --publish for the canonical saved source")
    require(not output.is_symlink(), "Export destination must not be a symbolic link")
    output = output.resolve()
    require(output == (ROOT / OUTPUT).resolve() if args.publish else output.is_relative_to((ROOT / ".local").resolve()), "Invalid export destination")
    require(output != source and (not output.exists() or not output.samefile(source)),
            "Export destination must not alias its authored source")
    require(not args.publish or source == (ROOT / SOURCE).resolve(), "Canonical export requires the canonical authored source")
    before = sha(source)
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False)
    data = read_scene()
    require(sha(source) == before, "Export modified its authored source")
    candles = read_candles(bpy.context.scene, C) if args.publish else None
    if args.publish:
        require(candles is not None or not (ROOT / CANDLE_OUTPUT).exists(),
                "Canonical source no longer supplies its existing candle pilot")
        if candles is not None:
            prepare_candles(ROOT, candles, data)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(canonical(data))
    if args.publish:
        receipt = {"version": 1, "source": SOURCE, "output": OUTPUT,
                   "sourceSHA256": before, "outputSHA256": sha(output),
                   "tools": {name: sha(ROOT/name) for name in TOOLS},
                   "geometryReadFromSavedObjects": True, "openArtistSceneTouched": False}
        (HERE / "manifest.json").write_bytes(canonical(receipt))
        if candles is not None:
            publish_candles(ROOT, candles, data)
    print(json.dumps({"outputSHA256": sha(output), **validate(data)}))


if __name__ == "__main__":
    main()
