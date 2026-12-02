#!/usr/bin/env python3
"""Bake a saved scratch room's indirect GI; never save or touch the artist session.

Run with Blender --background --factory-startup --python-exit-code 1 --python
this-file -- --output .local/fresh-room-bake [--publish]. No extra dependencies.
The colour-included indirect radiance is added through PBR emission, not a native
directional LightmapResource. Dynamic actors retain separate live direct shading.
"""
import argparse
import json
import math
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import validate as contract


def clean_path(path):
    contract.require(not path.is_symlink() and path.resolve() == path.absolute()
                     and (not path.exists() or path.stat().st_nlink == 1), "refuse aliased output")


def rounded(values):
    return [round(float(v), 8) for v in values]


def unlock(collection):
    # Derived surfaces are selection-locked for artists, including at collection
    # level. Only this fresh process changes the locks; the source is never saved.
    collection.hide_select = False
    for child in collection.children:
        unlock(child)


def srgb(value):
    return 12.92 * value if value <= .0031308 else 1.055 * value ** (1 / 2.4) - .055


def material(obj):
    contract.require(len(obj.data.materials) == 1, "one explicit material required: " + obj.name)
    value = obj.data.materials[0]
    contract.require(value and value.use_nodes, "node material required: " + obj.name)
    shaders = [node for node in value.node_tree.nodes if node.type == "BSDF_PRINCIPLED"]
    contract.require(len(shaders) == 1, "one Principled shader required: " + obj.name)
    node = shaders[0]
    for name in ("Base Color", "Roughness", "Metallic", "Alpha", "Emission Color", "Emission Strength"):
        contract.require(not node.inputs[name].is_linked, "constant material required: " + obj.name)
    contract.require(node.inputs["Alpha"].default_value == 1
                     and node.inputs["Emission Strength"].default_value == 0,
                     "opaque nonemissive surface required: " + obj.name)
    return value, {"colour": rounded(srgb(v) for v in node.inputs["Base Color"].default_value[:3]),
                   "roughness": float(node.inputs["Roughness"].default_value),
                   "metallic": float(node.inputs["Metallic"].default_value)}


def geometry(objects, basis, graph):
    result = []
    for obj in objects:
        _, surface = material(obj)
        evaluated = obj.evaluated_get(graph)
        transform = basis @ evaluated.matrix_world
        determinant = transform.to_3x3().determinant()
        # Retaining the original index order across a reflection would disagree
        # with transformed normals and RealityKit's triangle back-face culling.
        contract.require(math.isfinite(determinant) and determinant > 0,
                         "apply mirror/negative scale before bake (positive nonsingular world transform required): " + obj.name)
        mesh = evaluated.to_mesh(preserve_all_data_layers=True, depsgraph=graph)
        try:
            contract.require(mesh.uv_layers.active and mesh.uv_layers.active.name == "Lightmap",
                             "global active Lightmap UVs required: " + obj.name)
            mesh.calc_loop_triangles()
            normal_transform = transform.to_3x3().inverted().transposed()
            positions, normals, uvs, indices = [], [], [], []
            for triangle in mesh.loop_triangles:
                for loop in triangle.loops:
                    positions.append(rounded(transform @ mesh.vertices[mesh.loops[loop].vertex_index].co))
                    normals.append(rounded((normal_transform @ mesh.corner_normals[loop].vector).normalized()))
                    uvs.append(rounded(mesh.uv_layers.active.data[loop].uv))
                    indices.append(len(indices))
            result.append({"id": obj.get("ld_id"), "positions": positions, "normals": normals,
                           "uvs": uvs, "indices": indices,
                           "visible": not bool(obj.get("camera_hidden", False)), **surface})
        finally:
            evaluated.to_mesh_clear()
    return result


def lights(scene, basis):
    from mathutils import Vector
    result = []
    for obj in sorted((o for o in scene.objects if o.type == "LIGHT"), key=lambda o: o.name):
        lamp = obj.data
        contract.require(lamp.type == "SPOT" and not obj.hide_render, "only visible authored spots supported")
        position = basis @ obj.matrix_world.translation
        direction = basis.to_3x3() @ (obj.matrix_world.to_quaternion() @ Vector((0, 0, -1)))
        contract.require("ld_native_intensity" in obj and "ld_native_shadows" in obj,
                         "explicit native intensity/shadow calibration required")
        outer = math.degrees(lamp.spot_size)
        result.append({"id": obj.get("ld_id"), "type": "spot", "position": rounded(position),
                       "target": rounded(position + direction), "colour": rounded(srgb(v) for v in lamp.color),
                       "intensity": obj["ld_native_intensity"],
                       "radius": float(obj.get("ld_radius", lamp.cutoff_distance)),
                       "innerAngleDegrees": outer * (1 - lamp.spot_blend), "outerAngleDegrees": outer,
                       "blenderEnergyWatts": lamp.energy,
                       "shadow": {"enabled": bool(obj["ld_native_shadows"]), "lightSize": lamp.shadow_soft_size}})
    return result


def raw_pixels(image):
    values = [0.0] * (contract.SIZE * contract.SIZE * 4)
    image.pixels.foreach_get(values)
    output = bytearray(contract.BYTE_COUNT)
    for y in range(contract.SIZE):
        source = (contract.SIZE - y - 1) * contract.SIZE * 4
        for x in range(contract.SIZE):
            rgb = values[source + x * 4:source + x * 4 + 3]
            contract.require(all(math.isfinite(v) and 0 <= v <= 65504 for v in rgb), "invalid baked HDR value")
            struct.pack_into("<4e", output, (y * contract.SIZE + x) * 8, *rgb, 1)
    return bytes(output)


def bake(scene, objects, image):
    import bpy
    bpy.ops.object.select_all(action="DESELECT")
    # A single target atlas is cleared once. Other objects remain ray-visible,
    # while one receiver is selected at a time, avoiding multi-object clear rules.
    for index, obj in enumerate(objects):
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        scene.render.bake.use_clear = index == 0
        bpy.ops.object.bake(type="DIFFUSE")
        obj.select_set(False)
    return raw_pixels(image)


def main():
    import bpy
    import shell
    from mathutils import Matrix
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--publish", action="store_true")
    parser.add_argument("--samples", type=int, default=512)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    contract.require(bpy.app.background, "run in a separate background Blender process")
    contract.require(16 <= args.samples <= 1024, "samples must be 16..1024")
    root, output = contract.ROOT, args.output.absolute()
    clean_path(output)
    contract.require(output.is_relative_to(root / ".local") and not output.exists(),
                     "choose a fresh output directory under this worktree's .local")
    source = root / contract.SOURCE
    source_hash = contract.sha(source)
    tools = {name: contract.sha(root / name) for name in contract.TOOLS}
    inputs = {name: contract.sha(root / name) for name in contract.INPUTS}
    allocation = contract.allocation(root)
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False)
    scene = bpy.context.scene
    contract.validate_actor_source(scene.get("ld_room_actor_sourceSHA256"), inputs)
    shell.validate_current(scene)
    surfaces = bpy.data.collections.get("Room surfaces")
    actors = bpy.data.collections.get("Reference actors")
    contract.require(surfaces and actors, "missing source surface/actor collections")
    unlock(surfaces)
    objects = sorted((o for o in surfaces.all_objects if o.type == "MESH"), key=lambda o: str(o.get("ld_id", "")))
    contract.require(objects and all(not obj.hide_render for obj in objects), "hidden/missing bake receivers")
    for obj in objects:
        obj.hide_select = False
    for obj in actors.all_objects:
        obj.hide_render = True
    actors.hide_render = True
    basis = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    value = {"version": 1, "id": "room-lighting-comparison",
             "camera": json.loads(scene["ld_room_camera"]), "actor": json.loads(scene["ld_room_actor"]),
             "meshes": geometry(objects, basis, bpy.context.evaluated_depsgraph_get()),
             "lights": lights(scene, basis)}
    contract.check_uv_overlap([tuple(mesh["uvs"][i] for i in mesh["indices"][start:start + 3])
                               for mesh in value["meshes"] for start in range(0, len(mesh["indices"]), 3)])
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = args.samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.diffuse_bounces = 4
    scene.cycles.max_bounces = 8
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = True
    scene.render.bake.use_pass_color = True
    scene.render.bake.margin = 4
    scene.render.bake.target = "IMAGE_TEXTURES"
    scene.render.bake.use_selected_to_active = False
    image = bpy.data.images.new("Room indirect linear", width=contract.SIZE, height=contract.SIZE, alpha=True, float_buffer=True)
    image.colorspace_settings.name = "Linear Rec.709"
    for obj in objects:
        mat, _ = material(obj)
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        mat.node_tree.nodes.active = node
    settings = {"engine": scene.render.engine, "version": bpy.app.version_string, "type": "DIFFUSE",
                "direct": scene.render.bake.use_pass_direct, "indirect": scene.render.bake.use_pass_indirect,
                "colour": scene.render.bake.use_pass_color, "diffuseBounces": scene.cycles.diffuse_bounces,
                "maxBounces": scene.cycles.max_bounces, "samples": scene.cycles.samples,
                "adaptiveSampling": scene.cycles.use_adaptive_sampling,
                "margin": scene.render.bake.margin, "actorsExcludedFromBake": actors.hide_render,
                "sceneLinearPixels": image.is_float, "imageColourSpace": image.colorspace_settings.name}
    indirect = bake(scene, objects, image)
    scene.cycles.diffuse_bounces = 0
    scene.cycles.max_bounces = 0
    control = bake(scene, objects, image)
    normal_stats, control_stats = contract.pixels(indirect), contract.pixels(control)
    maximum_difference = max(abs(a[0] - b[0]) for a, b in zip(struct.iter_unpack("<e", indirect), struct.iter_unpack("<e", control)))
    value["indirect"] = {"file": Path(contract.TEXTURE).name, "size": [contract.SIZE, contract.SIZE],
                         "format": "rgba16Float", "origin": "top-left", "uvOrigin": "bottom-left",
                         "colourSpace": "scene-linear", "radianceBakedColorIncluded": True,
                         "bytes": len(indirect), "sha256": contract.digest(indirect)}
    contract.validate(value, indirect)
    contract.require(contract.sha(source) == source_hash, "saved source changed while baking")
    receipt = {"version": 1, "source": contract.SOURCE, "sourceSHA256": source_hash, "sourceUnchanged": True,
               "tools": tools, "inputs": inputs, "allocation": allocation,
               "outputs": {contract.OUTPUT: contract.digest(contract.canonical(value)),
                                           contract.TEXTURE: contract.digest(indirect)}, "bake": settings,
               "controls": {"indirect": normal_stats, "zeroBounce": control_stats,
                            "zeroBounceSettings": {"diffuseBounces": scene.cycles.diffuse_bounces,
                                                   "maxBounces": scene.cycles.max_bounces,
                                                   "direct": scene.render.bake.use_pass_direct,
                                                   "indirect": scene.render.bake.use_pass_indirect,
                                                   "colour": scene.render.bake.use_pass_color},
                            "maximumDifference": maximum_difference}}
    output.mkdir(parents=True)
    (output / Path(contract.OUTPUT).name).write_bytes(contract.canonical(value))
    (output / Path(contract.TEXTURE).name).write_bytes(indirect)
    (output / Path(contract.RECEIPT).name).write_bytes(contract.canonical(receipt))
    contract.verify(root, output)
    if args.publish:
        for name in (contract.OUTPUT, contract.TEXTURE, contract.RECEIPT):
            clean_path(root / name)
        for name in (contract.OUTPUT, contract.TEXTURE, contract.RECEIPT):
            destination = root / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes((output / destination.name).read_bytes())
        contract.verify(root)
    print("Room comparison: actual Cycles indirect GI and dark zero-bounce control verified" + (" and published" if args.publish else ""))


if __name__ == "__main__":
    main()
