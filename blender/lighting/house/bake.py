"""Bake candle-only indirect light from a linked rig, without saving either artist source."""
import argparse
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import contract
from shared import cycles_helpers

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
ZONE_LEVELS = {"cellar": -1, "ground": 0, "upper": 1}


def rounded(values):
    return [round(float(v), 8) for v in values]


def authored_world(obj, cache):
    if obj not in cache:
        contract.require(not obj.constraints and not obj.modifiers, "unsupported source constraint/modifier")
        matrix = obj.matrix_basis.copy()
        if obj.parent:
            matrix = authored_world(obj.parent, cache) @ obj.matrix_parent_inverse @ matrix
        contract.require(matrix.to_3x3().determinant() > 0, "apply reflected/singular source transform")
        cache[obj] = matrix
    return cache[obj]


def zone_for(point, normal, world):
    # Sample the space immediately in front of a surface. This gives a facade's
    # outer/inner face and a slab's top/ceiling separate, stable lighting ownership.
    sample = point + normal * .04
    for volume in world["layout"]["interiorVolumes"]:
        a, b, c, d = volume["bounds"]
        elevation = next(x["elevation"] for x in world["layout"]["levels"] if x["id"] == volume["level"])
        if a < sample.x < c and b < sample.z < d and elevation <= sample.y < elevation + 3:
            return next(name for name, level in ZONE_LEVELS.items() if level == volume["level"])
    return "outside"


def object_triangles(obj, matrix, world):
    mesh = obj.data
    mesh.calc_loop_triangles()
    normal_matrix = (C @ matrix).to_3x3().inverted().transposed()
    result = []
    for triangle in mesh.loop_triangles:
        loops = list(triangle.loops)
        points = [C @ (matrix @ mesh.vertices[mesh.loops[i].vertex_index].co) for i in loops]
        normals = [(normal_matrix @ mesh.corner_normals[i].vector).normalized() for i in loops]
        centre = sum(points, Vector()) / 3
        result.append((loops, points, normals, zone_for(centre, normals[0], world)))
    return result


def source_lights(scene):
    metadata = json.loads(scene["ld_house_lighting"])
    contract.require(set(metadata) == {"version", "lights", "nativeExposure"} and metadata["version"] == 1,
                     "invalid rig metadata")
    objects = {o.get("ld_id"): o for o in scene.objects if o.library is None and o.get("ld_kind") == "house-light"}
    contract.require(set(objects) == set(metadata["lights"]) and len(objects) == 6, "rig must own six linked lights")
    lights = []
    for identity in metadata["lights"]:
        obj = objects[identity]
        data = obj.data
        contract.require(obj.type == "LIGHT" and data.type == "SPOT" and obj.parent is None
                         and not obj.hide_render and data.use_shadow and data.use_custom_distance,
                         "expected visible authored shadowed spotlight")
        direction = C.to_3x3() @ (obj.rotation_euler.to_quaternion() @ Vector((0, 0, -1)))
        position = C @ obj.location
        outer = math.degrees(data.spot_size)
        def to_srgb(v):
            return 12.92*v if v <= .0031308 else 1.055*v**(1/2.4)-.055
        lights.append({"id": identity, "zone": obj["ld_zone"], "type": "spot",
                       "position": rounded(position), "target": rounded(position + direction),
                       "colour": rounded(to_srgb(v) for v in data.color), "intensity": obj["ld_native_intensity"],
                       "radius": data.cutoff_distance, "innerAngleDegrees": outer*(1-data.spot_blend),
                       "outerAngleDegrees": outer, "blenderEnergyWatts": data.energy,
                       "shadow": {"enabled": True, "lightSize": data.shadow_soft_size}})
    return metadata, lights


def parts(records, world):
    result = []
    blockers = {"positions": [], "normals": [], "indices": []}
    for (scope, identity), (obj, matrix, physical, receiver) in records.items():
        box = contract.expected_owners(world)[(scope, identity)]["box"]
        points = [C.to_3x3() @ v.co for v in obj.data.vertices]
        centre = Vector([(min(p[i] for p in points)+max(p[i] for p in points))/2 for i in range(3)])
        world_matrix = C @ matrix @ C @ Matrix.Translation(centre)
        groups = {}
        for loops, world_points, world_normals, zone in object_triangles(obj, matrix, world):
            group = groups.setdefault(zone, {"id": scope+":"+identity+":"+zone, "ownerScope": scope,
                "ownerNodeID": identity, "zone": zone, "positions": [], "normals": [], "uvs": [], "indices": [],
                "colour": box["colour"], "roughness": box["roughness"], "metallic": box["metallic"],
                "indirect": receiver and zone != "outside", "physical": physical,
                "worldMatrix": [rounded(world_matrix.col[i]) for i in range(4)]})
            for loop, world_point, world_normal in zip(loops, world_points, world_normals):
                index = len(group["positions"])
                group["indices"].append(index)
                group["positions"].append(rounded(C.to_3x3() @ obj.data.vertices[obj.data.loops[loop].vertex_index].co - centre))
                group["normals"].append(rounded(C.to_3x3() @ obj.data.corner_normals[loop].vector))
                group["uvs"].append(rounded(obj.data.uv_layers.active.data[loop].uv) if receiver else [0, 0])
                if physical:
                    blockers["indices"].append(len(blockers["positions"]))
                    blockers["positions"].append(rounded(world_point))
                    blockers["normals"].append(rounded(world_normal))
        result += list(groups.values())
    return result, blockers


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=512)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    root, output = contract.ROOT, args.output.absolute()
    contract.require(bpy.app.background and output.is_relative_to(root/".local") and not output.exists()
                     and not output.is_symlink() and 16 <= args.samples <= 1024, "use a fresh background .local output")
    sys.path.insert(0, str(root/"blender/levels/house"))
    from level import verify as verify_world
    verify_world()
    world = json.loads((root/contract.WORLD).read_text())
    source_hash, inputs = contract.sha(root/contract.SOURCE), {p: contract.sha(root/p) for p in contract.INPUTS}
    tools = {p: contract.sha(root/p) for p in contract.TOOLS}
    bpy.ops.wm.open_mainfile(filepath=str(root/contract.SOURCE), load_ui=False)
    scene = bpy.context.scene
    contract.require(len(bpy.data.libraries) == 1
                     and Path(bpy.path.abspath(bpy.data.libraries[0].filepath)).resolve() == root/contract.HOUSE,
                     "rig must link the current canonical house exactly once")
    metadata, lights = source_lights(scene)
    source_objects = {(o.get("ld_domain"), o.get("ld_runtime_id")): o for o in scene.objects
                      if o.get("ld_kind") == "visual" and o.type == "MESH"}
    helpers = set(bpy.data.collections["Presentation helpers"].all_objects)
    records, copies, transforms = {}, [], {}
    scratch = bpy.data.collections.new("Derived physical bake geometry")
    scene.collection.children.link(scratch)
    for key, owner in contract.expected_owners(world).items():
        obj = source_objects[key]
        matrix = authored_world(obj, transforms)
        physical = key[0] == "environment" and obj not in helpers and key[1] != "environment.void"
        receiver = physical and any(t[3] != "outside" for t in object_triangles(obj, matrix, world))
        if physical:
            copy = obj.copy()
            copy.data = obj.data.copy()
            copy.data.materials.clear()
            copy.data.materials.append(obj.data.materials[0].copy())
            copy.parent = None
            copy.matrix_world = matrix
            copy.hide_render = False
            copy.hide_viewport = False
            copy.hide_set(False)
            copy.hide_select = False
            scratch.objects.link(copy)
            obj = copy
            if receiver:
                copy.data.uv_layers.new(name="Lightmap")
                copies.append(copy)
        records[key] = (obj, matrix, physical, receiver)
    # Exclude linked editor/legacy-light collections only in this new process.
    for layer in bpy.context.view_layer.layer_collection.children:
        if layer.collection.library is not None:
            layer.exclude = True
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in copies:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.014, scale_to_bounds=True)
    bpy.ops.uv.pack_islands(rotate=True, margin=.014)
    bpy.ops.object.mode_set(mode="OBJECT")
    surfaces, blockers = parts(records, world)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = args.samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.diffuse_bounces, scene.cycles.max_bounces = 4, 8
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = True
    scene.render.bake.use_pass_color = True
    scene.render.bake.margin = 4
    scene.render.bake.target = "IMAGE_TEXTURES"
    scene.render.bake.use_selected_to_active = False
    image = bpy.data.images.new("House indirect linear", width=512, height=512, alpha=True, float_buffer=True)
    image.colorspace_settings.name = "Linear Rec.709"
    for obj in copies:
        material = obj.data.materials[0]
        node = material.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        material.node_tree.nodes.active = node
    helper = cycles_helpers()
    visible_lights = sorted(o.name for o in scene.objects if o.type == "LIGHT" and o.visible_get())
    contract.require(visible_lights == sorted(x["id"] for x in lights), "unexpected active source light")
    settings = {"engine": scene.render.engine, "version": bpy.app.version_string, "type": "DIFFUSE",
                "samples": scene.cycles.samples, "direct": scene.render.bake.use_pass_direct,
                "indirect": scene.render.bake.use_pass_indirect, "colour": scene.render.bake.use_pass_color,
                "diffuseBounces": scene.cycles.diffuse_bounces, "maxBounces": scene.cycles.max_bounces,
                "adaptiveSampling": scene.cycles.use_adaptive_sampling, "margin": scene.render.bake.margin,
                "activeLights": visible_lights, "sunEnabled": False,
                "worldStrength": scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value,
                "dynamicGeometryExcluded": all(key[0] != "stage" for key, record in records.items() if record[2]),
                "sceneLinearPixels": True, "imageColourSpace": image.colorspace_settings.name}
    indirect = helper.bake(scene, copies, image)
    scene.cycles.diffuse_bounces, scene.cycles.max_bounces = 0, 0
    black = helper.bake(scene, copies, image)
    zero_settings = {"diffuseBounces": scene.cycles.diffuse_bounces, "maxBounces": scene.cycles.max_bounces,
                     "direct": scene.render.bake.use_pass_direct, "indirect": scene.render.bake.use_pass_indirect,
                     "colour": scene.render.bake.use_pass_color}
    value = {"version": 1, "id": "house-lighting", "camera": {"nativeExposure": metadata["nativeExposure"]},
             "worldSHA256": inputs[contract.WORLD], "parts": surfaces, "blockers": blockers, "lights": lights,
             "atlas": {"file": Path(contract.TEXTURE).name, "size": [512, 512], "format": "rgba16Float",
                       "origin": "top-left", "uvOrigin": "bottom-left", "colourSpace": "scene-linear",
                       "radianceBakedColorIncluded": True, "bytes": len(indirect), "sha256": contract.digest(indirect)}}
    stats = contract.validate(value, indirect, world, inputs[contract.WORLD])
    contract.require(contract.sha(root/contract.SOURCE) == source_hash
                     and inputs == {p: contract.sha(root/p) for p in contract.INPUTS}, "source changed during bake")
    receipt = {"version": 1, "source": contract.SOURCE, "sourceSHA256": source_hash, "sourceUnchanged": True,
               "inputs": inputs, "tools": tools, "outputs": {contract.OUTPUT: contract.digest(contract.canonical(value)),
                 contract.TEXTURE: contract.digest(indirect)}, "allocation": contract.allocation(root),
               "bake": settings,
               "controls": {"indirect": stats, "zeroBounce": contract.numeric.pixels(black),
                            "zeroBounceSettings": zero_settings}}
    output.mkdir(parents=True)
    for name, data in [(contract.OUTPUT, contract.canonical(value)), (contract.TEXTURE, indirect),
                       (contract.RECEIPT, contract.canonical(receipt))]:
        (output/Path(name).name).write_bytes(data)
    contract.verify(root, output)
    if args.publish:
        for name in (contract.OUTPUT, contract.TEXTURE, contract.RECEIPT):
            destination = root/name
            contract.require(not destination.is_symlink(), "refuse aliased output")
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes((output/destination.name).read_bytes())
        contract.verify(root)
    print(json.dumps({"parts": len(surfaces), "owners": len(records), "GIreceivers": len(copies),
                      "blockerTriangles": len(blockers["indices"])//3, "allocation": receipt["allocation"], "GI": stats}))


if __name__ == "__main__":
    main()
