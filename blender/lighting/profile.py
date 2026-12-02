"""The bounded house sunset profile shared by exports and offline captures."""
import copy
import json
import math
from pathlib import Path

WORLD_SOURCE = "apple/sources/content/house-level.json"
PROFILE_TOOL = "blender/lighting/profile.py"
LIGHT_IDS = {"key": "lighting.key", "fill": "lighting.fill"}


def require(condition, message):
    if not condition:
        raise ValueError("Lighting: " + message)


def finite(value):
    return type(value) in (int, float) and math.isfinite(value)


def vector(value):
    return isinstance(value, list) and len(value) == 3 and all(finite(v) for v in value)


def srgb(value):
    return 12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055


def linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def validate_profile(value):
    require(isinstance(value, dict) and set(value) == {"version", "id", "exposure", "key", "fill"}
            and type(value["version"]) is int and value["version"] == 1 and value["id"] == "sunset",
            "unsupported sunset profile")
    require(finite(value["exposure"]) and -4 <= value["exposure"] <= 4, "invalid exposure")
    for name in LIGHT_IDS:
        lamp = value[name]
        require(isinstance(lamp, dict) and set(lamp) == {"direction", "colour", "energy"}, "invalid " + name + " fields")
        require(vector(lamp["direction"]) and abs(math.sqrt(sum(v * v for v in lamp["direction"])) - 1) <= 0.0001,
                "nonunit " + name + " direction")
        require(vector(lamp["colour"]) and all(0 <= v <= 1 for v in lamp["colour"]), "invalid " + name + " colour")
        require(finite(lamp["energy"]) and 0 < lamp["energy"] <= 20, "invalid " + name + " energy")
    return value


def load_profile(root, source=WORLD_SOURCE):
    require(source == WORLD_SOURCE, "unsupported lighting source")
    world = json.loads((Path(root) / source).read_text())
    require(isinstance(world, dict) and type(world.get("version")) is int and world.get("version") == 2
            and world.get("id") == "house", "unsupported world source")
    return validate_profile(world.get("lighting"))


def resolve_recipe(recipe, root):
    """World sprites use authored sunset; actors use one fixed neutral capture rig."""
    if recipe.get("lightingSource") == "soft-neutral":
        require(not set(recipe["render"]) & {"key", "fill", "exposure"}, "duplicated recipe lighting")
        effective = copy.deepcopy(recipe)
        effective["render"].update(exposure=0,
            key={"position": [.5, math.sqrt(.5), .5], "colour": [1, 1, 1], "energy": 2},
            fill={"position": [-.5, math.sqrt(.5), -.5], "colour": [1, 1, 1], "energy": 1})
        return effective
    require(recipe.get("lightingSource") == WORLD_SOURCE, "missing world lighting source")
    require(not set(recipe["render"]) & {"key", "fill", "exposure"}, "duplicated recipe lighting")
    profile = load_profile(root, recipe["lightingSource"])
    effective = copy.deepcopy(recipe)
    effective["render"]["exposure"] = profile["exposure"]
    for name in LIGHT_IDS:
        lamp = profile[name]
        effective["render"][name] = {"position": [-v for v in lamp["direction"]],
                                     "colour": lamp["colour"].copy(), "energy": lamp["energy"]}
    return effective


def actual_lights(lights, basis):
    """Record actual Blender lamps in runtime coordinates, including their colour."""
    from mathutils import Vector
    return {name: {"direction": list(basis.to_3x3() @ (lamp.matrix_world.to_quaternion() @ Vector((0, 0, -1)))),
                   "energy": lamp.data.energy, "colour": [srgb(v) for v in lamp.data.color]}
            for name, lamp in lights.items()}


def validate_capture_lights(actual, render):
    require(isinstance(actual, dict) and set(LIGHT_IDS) <= set(actual), "missing actual lamps")
    for name in LIGHT_IDS:
        lamp, expected = actual[name], render[name]
        require(isinstance(lamp, dict) and set(lamp) == {"direction", "colour", "energy"}, "invalid actual lamp fields")
        require(vector(lamp.get("direction")) and vector(lamp.get("colour")) and finite(lamp.get("energy")),
                "invalid actual " + name + " lamp")
        require(abs(lamp["energy"] - expected["energy"]) <= 0.00001
                and max(abs(a + b) for a, b in zip(lamp["direction"], expected["position"])) <= 0.00001
                and max(abs(a - b) for a, b in zip(lamp["colour"], expected["colour"])) <= 0.00001,
                "actual " + name + " lamp differs from world profile")


def read_scene_profile(scene, objects, basis):
    """Read actual SUNs; editor floor exclusions are restored by complete_scene first."""
    from mathutils import Vector
    try:
        links = json.loads(scene.get("ld_lighting", "null"))
    except (TypeError, ValueError) as error:
        raise ValueError("Lighting: invalid source lamp links") from error
    require(links == {"version": 1, "id": "sunset", **LIGHT_IDS} and type(links["version"]) is int,
            "invalid source lamp links")
    require({o.get("ld_id") for o in scene.objects
             if (o.type == "LIGHT" or o.get("ld_kind") == "light")
             and o.get("ld_kind") != "pilot-light"}
            == set(LIGHT_IDS.values()), "missing or extra source lamps")
    result = {"version": 1, "id": "sunset", "exposure": scene.view_settings.exposure}
    for name, identity in LIGHT_IDS.items():
        obj = objects.get(identity)
        require(obj is not None and obj.type == "LIGHT" and obj.data.type == "SUN" and obj.get("ld_kind") == "light",
                "expected tagged SUN " + identity)
        require(obj.parent is None and not obj.constraints and all(abs(v - 1) < 0.000001 for v in obj.scale),
                "source SUN must be unparented with positive unit scale")
        require(obj.data.use_shadow is False, "source SUN shadows are unsupported")
        require(not obj.hide_render and not obj.hide_viewport and not obj.hide_get() and obj.visible_get(),
                "hidden source lamp " + identity)
        def collection_hidden(collection, inherited=False):
            hidden = inherited or collection.hide_render or collection.hide_viewport
            if obj.name in collection.objects:
                require(not hidden, "hidden source lamp collection " + identity)
            for child in collection.children:
                collection_hidden(child, hidden)
        collection_hidden(scene.collection)
        require(all(math.isfinite(v) for row in obj.matrix_world for v in row), "nonfinite source lamp transform")
        rotation = obj.matrix_world.to_quaternion()
        direction = basis.to_3x3() @ (rotation @ Vector((0, 0, -1)))
        result[name] = {"direction": [float(format(v, ".9g")) for v in direction],
                        "colour": [float(format(srgb(v), ".9g")) for v in obj.data.color],
                        "energy": float(format(obj.data.energy, ".9g"))}
    return validate_profile(result)


def read_blender(scene, basis=None):
    """Validate editor lamp visibility before an exporter temporarily enables geometry."""
    from mathutils import Matrix
    if basis is None:
        basis = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    require(scene.display_settings.display_device == "sRGB" and scene.view_settings.view_transform == "Standard"
            and scene.view_settings.look == "None" and scene.view_settings.gamma == 1,
            "source colour management differs from fixed capture profile")
    objects = {}
    for obj in scene.objects:
        identity = obj.get("ld_id")
        require(identity not in objects or identity not in LIGHT_IDS.values(), "duplicate source lamp ID")
        objects[identity] = obj
    return read_scene_profile(scene, objects, basis)
