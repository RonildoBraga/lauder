"""Explicit, bounded room-shell authoring controls; no saving or automatic export.

The artist edits three wire controls. Updating derives separate floor, wall and
roof boxes, preserving independent camera visibility and physical light blockers.
This prototype does not replace the production house or its runtime schema.

Any later house migration must reproduce the saved baseline's footprint, floor
elevations, openings, stairs, collision bounds and independently owned visibility
parts before replacing its authored source. Fewer editing controls do not imply
one runtime mesh or one indivisible camera/light-occlusion owner.
"""
import itertools
import hashlib
import json
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CONTROL_IDS = {name: "room.control." + name for name in ("footprint", "door", "window")}
GENERATED = "room.shell"
EPSILON = 0.00001
PRODUCER_HASH = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
RECEIPT = "ld_room_shell_receipt"


def require(condition, reason):
    if not condition:
        raise ValueError("Room shell: " + reason)


def _find(scene, identity):
    found = [obj for obj in scene.objects if obj.get("ld_id") == identity]
    require(len(found) <= 1, "duplicate source identity " + identity)
    return found[0] if found else None


def _collections(parent):
    yield parent
    for child in parent.children:
        yield from _collections(child)


def _collection(scene, name, tag):
    found = [item for item in _collections(scene.collection) if item.get(tag)]
    require(len(found) <= 1, "duplicate collection " + name)
    if found:
        return found[0]
    collection = bpy.data.collections.new(name)
    collection[tag] = True
    scene.collection.children.link(collection)
    return collection


def _hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                     allow_nan=False).encode()).hexdigest()


def _object_state(obj):
    # UV packing and camera/selection flags are deliberately independent from
    # physical shell construction. Changing those does not stale the shell.
    return {"id": obj.get("ld_id"), "type": obj.type,
            "parent": obj.parent.get("ld_id") if obj.parent else None,
            "matrix": [list(row) for row in obj.matrix_world],
            "collections": sorted(c.name for c in obj.users_collection),
            "vertices": [list(vertex.co) for vertex in obj.data.vertices] if obj.type == "MESH" else [],
            "edges": [list(edge.vertices) for edge in obj.data.edges] if obj.type == "MESH" else [],
            "faces": [[list(face.vertices), face.material_index] for face in obj.data.polygons]
                     if obj.type == "MESH" else [],
            "materials": [slot.material.name if slot.material else None for slot in obj.material_slots],
            "modifiers": [modifier.type for modifier in obj.modifiers]}


def _control_signature(scene):
    controls = [_find(scene, CONTROL_IDS[name]) for name in CONTROL_IDS]
    require(all(controls), "create the three room controls first")
    keys = ("wall_height", "wall_thickness", "floor_thickness", "roof_thickness",
            "camera_base_height", "wall_side")
    return _hash([{**_object_state(obj), "parameters": {key: obj.get(key) for key in keys}}
                  for obj in controls])


def _geometry_signature(scene):
    found = [c for c in _collections(scene.collection) if c.get("ld_room_generated_collection")]
    require(len(found) == 1, "missing or duplicate generated collection; Update shell first")
    collection = found[0]
    return _hash({"parents": sorted(c.name for c in _collections(scene.collection)
                                    if collection.name in c.children),
                  "children": sorted(collection.children.keys()),
                  "objects": [{**_object_state(obj), "camera_hidden": obj.get("camera_hidden"),
                               "generated": obj.get("ld_room_generated"),
                               "role": obj.get("ld_role"), "order": obj.get("ld_order")}
                              for obj in sorted(collection.objects, key=lambda o: o.get("ld_id", o.name))]})


def validate_current(scene):
    """Read-only freshness check before packing/baking; never repairs or saves."""
    bpy.context.view_layer.update()
    try:
        receipt = json.loads(scene.get(RECEIPT, "null"))
    except (TypeError, ValueError) as error:
        raise ValueError("Room shell: invalid receipt; Update shell first") from error
    require(isinstance(receipt, dict) and set(receipt) == {"producer", "controls", "geometry"},
            "missing shell receipt; Update shell first")
    require(receipt["producer"] == PRODUCER_HASH, "shell helper changed; Update shell and repack UVs first")
    require(receipt["controls"] == _control_signature(scene), "controls changed; Update shell and repack UVs first")
    require(receipt["geometry"] == _geometry_signature(scene), "generated shell changed; Update shell and repack UVs first")
    return receipt


def _box(collection, name, identity, low, high):
    middle = (Vector(low) + Vector(high)) / 2
    vertices = [C.to_3x3() @ (Vector(point) - middle)
                for point in itertools.product(*zip(low, high))]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1),
             (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    mesh = bpy.data.meshes.new(name + ".mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj["ld_id"] = identity
    obj.location = C.to_3x3() @ middle
    collection.objects.link(obj)
    return obj


def create_controls(scene):
    """Create the default controls only in a scene that has none; return their objects."""
    controls = {name: _find(scene, identity) for name, identity in CONTROL_IDS.items()}
    if any(controls.values()):
        require(all(controls.values()), "partial controls; refusing to replace authored objects")
        return controls
    collection = _collection(scene, "Room controls", "ld_room_controls")
    mesh = bpy.data.meshes.new("Room footprint.mesh")
    mesh.from_pydata([C.to_3x3() @ Vector(point) for point in
                     [(-3, 0, -2.5), (3, 0, -2.5), (3, 0, 2.5), (-3, 0, 2.5)]], [], [(0, 1, 2, 3)])
    mesh.update()
    footprint = bpy.data.objects.new("Room footprint", mesh)
    footprint["ld_id"] = CONTROL_IDS["footprint"]
    collection.objects.link(footprint)
    for name, value in {"wall_height": 3.2, "wall_thickness": 0.24,
                        "floor_thickness": 0.18, "roof_thickness": 0.2,
                        "camera_base_height": 0.6}.items():
        footprint[name] = value
    door = _box(collection, "Door opening", CONTROL_IDS["door"],
                [0.8, 0, 2.14], [2, 2.2, 2.86])
    window = _box(collection, "Window opening", CONTROL_IDS["window"],
                  [2.64, 1.2, -1.55], [3.36, 2.4, -0.05])
    door["wall_side"], window["wall_side"] = "front", "right"
    controls = {"footprint": footprint, "door": door, "window": window}
    for name, obj in controls.items():
        obj["ld_kind"] = "room-control"
        obj.display_type = "WIRE"
        obj.show_in_front = True
        obj.hide_render = True
        obj.color = (0.1, 0.75, 0.85, 1) if name == "footprint" else (1, 0.55, 0.15, 1)
        if obj is not footprint:
            obj.parent = footprint
    return controls


def bounds(obj):
    """Actual authored mesh bounds in runtime XYZ, including the control transform."""
    require(obj.type == "MESH" and not obj.modifiers, "controls require plain editable meshes")
    points = [C @ (obj.matrix_world @ vertex.co) for vertex in obj.data.vertices]
    require(points and all(math.isfinite(value) for p in points for value in p), "nonfinite control")
    return ([min(p[axis] for p in points) for axis in range(3)],
            [max(p[axis] for p in points) for axis in range(3)])


def _positive(obj, name):
    value = obj.get(name)
    require(type(value) in (int, float) and math.isfinite(value) and value > 0,
            "positive finite " + name + " required")
    return float(value)


def _rectangles(start, end, height, holes, cut):
    """Decompose a side profile around openings; merge equal runs vertically."""
    xs = sorted({start, end, *(v for hole in holes for v in hole[:2])})
    ys = sorted({0.0, height, *(v for hole in holes for v in hole[2:]),
                 *([cut] if 0 < cut < height else [])})
    rectangles = []
    active = {}
    for bottom, top in zip(ys, ys[1:]):
        runs = []
        for left, right in zip(xs, xs[1:]):
            u, y = (left + right) / 2, (bottom + top) / 2
            if any(a < u < b and c < y < d for a, b, c, d in holes):
                continue
            if runs and abs(runs[-1][1] - left) < EPSILON:
                runs[-1][1] = right
            else:
                runs.append([left, right])
        hidden = cut > 0 and bottom >= cut - EPSILON
        next_active = {}
        for left, right in runs:
            key = (left, right, hidden)
            if key in active:
                index = active[key]
                rectangles[index][3] = top
            else:
                index = len(rectangles)
                rectangles.append([left, right, bottom, top, hidden])
            next_active[key] = index
        active = next_active
    return sorted(rectangles, key=lambda row: (row[2], row[0], row[3], row[1]))


def update_shell(scene):
    """Explicitly replace only derived surfaces; return the generated mesh objects.

    Rebuilding invalidates derived UVs/bakes. It never saves the source, exports
    content, changes an artist's unrelated objects, or edits production gameplay.
    """
    controls = {name: _find(scene, identity) for name, identity in CONTROL_IDS.items()}
    require(all(controls.values()), "create the three room controls first")
    bpy.context.view_layer.update()
    footprint = controls["footprint"]
    low, high = bounds(footprint)
    require(len(footprint.data.vertices) == 4 and len(footprint.data.polygons) == 1
            and abs(high[1] - low[1]) < EPSILON
            and high[0] - low[0] > 0.5 and high[2] - low[2] > 0.5,
            "footprint must remain a horizontal rectangle")
    corners = {(round((C @ (footprint.matrix_world @ v.co)).x, 5),
                round((C @ (footprint.matrix_world @ v.co)).z, 5)) for v in footprint.data.vertices}
    require(corners == {(round(x, 5), round(z, 5))
                        for x, z in itertools.product((low[0], high[0]), (low[2], high[2]))},
            "footprint must remain axis aligned")
    height = _positive(footprint, "wall_height")
    thickness = _positive(footprint, "wall_thickness")
    floor = _positive(footprint, "floor_thickness")
    roof = _positive(footprint, "roof_thickness")
    cut = _positive(footprint, "camera_base_height")
    require(cut < height and thickness < min(high[0] - low[0], high[2] - low[2]) / 2,
            "wall thickness/base height exceeds room extent")
    sides = {
        "front": (0, low[0] - thickness, high[0] + thickness, 2, high[2], high[2] + thickness),
        "back": (0, low[0] - thickness, high[0] + thickness, 2, low[2] - thickness, low[2]),
        "left": (2, low[2], high[2], 0, low[0] - thickness, low[0]),
        "right": (2, low[2], high[2], 0, high[0], high[0] + thickness),
    }
    openings = {side: [] for side in sides}
    for name in ("door", "window"):
        obj = controls[name]
        require(obj.get("wall_side") in sides, "opening requires a known wall side")
        axis, start, end, normal, near, far = sides[obj["wall_side"]]
        a, b = bounds(obj)
        require(len(obj.data.vertices) == 8 and len(obj.data.polygons) == 6
                and all(b[i] - a[i] > EPSILON for i in range(3)), "opening must remain a box")
        actual = {tuple(round(value, 5) for value in C @ (obj.matrix_world @ vertex.co))
                  for vertex in obj.data.vertices}
        expected = {tuple(round(value, 5) for value in point)
                    for point in itertools.product(*zip(a, b))}
        require(actual == expected, "opening must remain an axis-aligned box")
        require(a[normal] <= near + EPSILON and b[normal] >= far - EPSILON,
                "opening cutter must span its wall thickness")
        require(start + EPSILON < a[axis] < b[axis] < end - EPSILON
                and a[1] >= low[1] - EPSILON and b[1] < low[1] + height - EPSILON,
                "opening must fit within its wall")
        require(abs(a[1] - low[1]) < EPSILON if name == "door" else a[1] > low[1] + EPSILON,
                "door must meet the floor; window must have a sill")
        openings[obj["wall_side"]].append([a[axis], b[axis], max(0, a[1] - low[1]), b[1] - low[1]])
    materials = {}
    for role, name in (("wall", "Room plaster"), ("floor", "Room floor"), ("roof", "Room roof")):
        mat = bpy.data.materials.get(name)
        require(mat is not None and mat.use_nodes
                and sum(n.type == "BSDF_PRINCIPLED" for n in mat.node_tree.nodes) == 1
                and all(not socket.is_linked for node in mat.node_tree.nodes
                        if node.type == "BSDF_PRINCIPLED" for socket in node.inputs),
                "create the constant Principled material " + name + " first")
        materials[role] = mat
    specs = [("floor", "floor", [low[0] - thickness, low[1] - floor, low[2] - thickness],
              [high[0] + thickness, low[1], high[2] + thickness], False)]
    for side, (axis, start, end, normal, near, far) in sides.items():
        rectangles = _rectangles(start, end, height, openings[side], cut if side in ("front", "right") else 0)
        for index, (left, right, bottom, top, hidden) in enumerate(rectangles):
            a, b = list(low), list(high)
            a[axis], b[axis], a[normal], b[normal] = left, right, near, far
            a[1], b[1] = low[1] + bottom, low[1] + top
            specs.append(("wall." + side + "." + str(index), "wall", a, b, hidden))
    specs.append(("roof", "roof", [low[0] - thickness, low[1] + height, low[2] - thickness],
                  [high[0] + thickness, low[1] + height + roof, high[2] + thickness], True))
    # Validate everything before removing a previous generated result.
    collection = _collection(scene, "Room generated surfaces", "ld_room_generated_collection")
    require(all(obj.get("ld_room_generated") for obj in collection.objects),
            "generated collection contains authored objects; refusing to replace it")
    surfaces = scene.collection.children.get("Room surfaces")
    if surfaces is None:
        surfaces = bpy.data.collections.new("Room surfaces")
        scene.collection.children.link(surfaces)
    if collection.name not in surfaces.children:
        surfaces.children.link(collection)
    if collection.name in scene.collection.children:
        scene.collection.children.unlink(collection)
    for obj in list(collection.objects):
        mesh = obj.data if obj.type == "MESH" else None
        bpy.data.objects.remove(obj, do_unlink=True)
        if mesh is not None and mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    collection.hide_select = True
    result = []
    for order, (name, role, a, b, hidden) in enumerate(specs):
        obj = _box(collection, "Room " + name, GENERATED + "." + name, a, b)
        obj.data.materials.append(materials[role])
        obj["ld_kind"], obj["ld_room_generated"], obj["ld_role"] = "room-generated", True, role
        obj["ld_order"], obj["camera_hidden"] = order, bool(hidden)
        obj.hide_select = True
        result.append(obj)
    bpy.context.view_layer.update()
    scene[RECEIPT] = json.dumps({"producer": PRODUCER_HASH, "controls": _control_signature(scene),
                                "geometry": _geometry_signature(scene)}, sort_keys=True)
    return result


class LAUDERROOM_OT_update_shell(bpy.types.Operator):
    bl_idname = "lauder_room.update_shell"
    bl_label = "Update shell"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        try:
            update_shell(context.scene)
        except ValueError as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class LAUDERROOM_PT_shell(bpy.types.Panel):
    bl_label = "Room shell"
    bl_idname = "LAUDERROOM_PT_shell"
    bl_space_type, bl_region_type, bl_category = "VIEW_3D", "UI", "Lauder"

    def draw(self, context):
        layout = self.layout
        footprint = _find(context.scene, CONTROL_IDS["footprint"])
        if footprint is None:
            layout.label(text="Open the room comparison source.")
            return
        layout.label(text="Edit the three wire controls, then update.")
        for name in ("wall_height", "wall_thickness", "floor_thickness", "roof_thickness"):
            layout.prop(footprint, '["' + name + '"]', text=name.replace("_", " ").title())
        layout.operator(LAUDERROOM_OT_update_shell.bl_idname)
        layout.label(text="Repack/rebake lighting after geometry edits.")


def register():
    """Explicit per-session Text Editor registration; never installs an add-on."""
    for cls in (LAUDERROOM_PT_shell, LAUDERROOM_OT_update_shell):
        old = getattr(bpy.types, cls.__name__, None)
        if old is not None:
            bpy.utils.unregister_class(old)
    for cls in (LAUDERROOM_OT_update_shell, LAUDERROOM_PT_shell):
        bpy.utils.register_class(cls)


if __name__ == "__main__":
    register()
