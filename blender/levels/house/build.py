"""One-time migration into a NEW authored level; never rebuild an existing saved house."""
import argparse
import copy
import itertools
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from level import ROOT, SOURCE, require, validate
from lighting.profile import LIGHT_IDS, linear
sys.path.insert(0, str(ROOT / "blender/scripts"))
from privacy import forget_local_paths

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bootstrap", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=ROOT / SOURCE)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    require(bpy.app.background, "Use a separate background Blender process")
    source, destination = args.bootstrap.resolve(), args.output.resolve()
    require(source.is_relative_to((ROOT / ".local").resolve()), "Bootstrap is a private one-time input")
    require(not destination.exists() and not destination.is_symlink(), "Refusing to overwrite an authored Blender source")
    require(destination == (ROOT/SOURCE).resolve() or destination.is_relative_to((ROOT/".local").resolve()), "Invalid new source destination")
    original = json.loads(source.read_text())
    validate(original)
    document = copy.deepcopy(original)
    lighting = document.pop("lighting")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene["ld_world_version"] = 2
    scene["ld_world_id"] = "house"
    visuals = bpy.data.collections.new("World visual meshes")
    semantics = bpy.data.collections.new("Semantic markers - wire")
    scene.collection.children.link(visuals)
    scene.collection.children.link(semantics)
    lamps = bpy.data.collections.new("Lighting")
    scene.collection.children.link(lamps)
    scene["ld_lighting"] = json.dumps({"version": 1, "id": "sunset", **LIGHT_IDS}, sort_keys=True)
    scene.view_settings.exposure = lighting["exposure"]
    scene.display_settings.display_device = "sRGB"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.gamma = 1
    for name, identity in LIGHT_IDS.items():
        spec = lighting[name]
        data = bpy.data.lights.new(identity, "SUN")
        data.energy = spec["energy"]
        data.color = [linear(v) for v in spec["colour"]]
        data.use_shadow = False
        lamp = bpy.data.objects.new(identity, data)
        lamp["ld_id"], lamp["ld_kind"] = identity, "light"
        lamp.rotation_euler = (C.to_3x3() @ Vector(spec["direction"])).to_track_quat("-Z", "Y").to_euler()
        lamps.objects.link(lamp)
    objects = {}

    def material(colour, unlit=False, roughness=1, metallic=0):
        mat = bpy.data.materials.new("World primitive material")
        mat.use_nodes = True
        mat["ld_unlit"] = unlit
        linear = lambda x: x/12.92 if x <= 0.04045 else ((x+0.055)/1.055)**2.4
        rgba = (*[linear(x) for x in colour], 1)
        mat.diffuse_color = rgba
        if unlit:
            mat.node_tree.nodes.clear()
            shader = mat.node_tree.nodes.new("ShaderNodeEmission")
            shader.inputs["Color"].default_value = rgba
            shader.inputs["Strength"].default_value = 1
            out = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
            mat.node_tree.links.new(shader.outputs[0], out.inputs["Surface"])
        else:
            shader = mat.node_tree.nodes.get("Principled BSDF")
            shader.inputs["Base Color"].default_value = rgba
            shader.inputs["Roughness"].default_value = roughness
            shader.inputs["Metallic"].default_value = metallic
        return mat

    def create(identity, kind, size=None, colour=None):
        require(identity not in objects, "Duplicate authored object ID")
        mesh = None
        if size is not None:
            mesh = bpy.data.meshes.new(identity + ".mesh")
            corners = list(itertools.product((-0.5, 0.5), repeat=3))
            vertices = [C.to_3x3() @ Vector([a*b for a,b in zip(point,size)]) for point in corners]
            faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1),
                     (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
            mesh.from_pydata(vertices, [], faces)
            mesh.update()
        obj = bpy.data.objects.new(identity, mesh)
        (visuals if kind == "visual" else semantics).objects.link(obj)
        obj["ld_id"], obj["ld_kind"] = identity, kind
        if kind != "visual":
            obj.hide_render = True
            obj.display_type = "WIRE"
            obj.color = (0.2, 0.8, 0.65, 1)
        if mesh:
            obj.data.materials.append(material(colour or [0.2,0.8,0.65]))
        objects[identity] = obj
        return obj

    def place(obj, position, rotation=None):
        q = rotation or [0,0,0,1]
        matrix = Quaternion((q[3],q[0],q[1],q[2])).to_matrix().to_4x4()
        matrix.translation = Vector(position)
        obj.matrix_local = C @ matrix @ C

    # Real visual objects retain the original scene graph, not embedded mesh descriptors.
    for domain, presentation in document["presentation"].items():
        nodes = original["presentation"][domain]["nodes"]
        for index, node in enumerate(nodes):
            box = node["box"]
            obj = create("visual."+domain+"."+node["id"], "visual", box["size"] if box else None)
            obj.name = node["name"] or node["id"]
            obj["ld_domain"], obj["ld_runtime_id"] = domain, node["id"]
            obj["ld_index"], obj["ld_order"], obj["ld_name"] = index, node["order"], node["name"]
            if node["spriteID"] is not None:
                obj["ld_sprite_id"] = node["spriteID"]
            if box:
                obj.data.materials.clear()
                obj.data.materials.append(material(box["colour"],box["unlit"],box["roughness"],box["metallic"]))
        for node in nodes:
            obj = objects["visual."+domain+"."+node["id"]]
            if node["parent"] is not None:
                obj.parent = objects["visual."+domain+"."+node["parent"]]
            place(obj,node["position"],node["rotation"])
            obj.hide_render = not node["enabled"]
        presentation["nodes"] = {"$nodes": domain}
    bpy.context.view_layer.update()

    def ref(obj, component):
        return {"$object": obj["ld_id"], "value": component}

    def preserve_parent(obj, parent):
        matrix = obj.matrix_world.copy()
        obj.parent = parent
        obj.matrix_world = matrix

    def marker(name, low, high, parent=None):
        obj = create("marker."+name, "marker", [b-a for a,b in zip(low,high)])
        place(obj,[(a+b)/2 for a,b in zip(low,high)])
        bpy.context.view_layer.update()
        if parent is not None:
            preserve_parent(obj,parent)
        return obj

    def rectangle(name, value, height=0.02, elevation=0, parent=None):
        return marker(name,[value[0],elevation,value[1]], [value[2],elevation+height,value[3]], parent)

    def point(name, position, elevation=0, parent=None):
        obj = create("marker."+name,"marker")
        place(obj,[position[0],elevation,position[1]])
        bpy.context.view_layer.update()
        if parent is not None:
            preserve_parent(obj,parent)
        return obj

    def owner(name, parent=None):
        obj = create("owner."+name,"authoring")
        if parent is not None:
            obj.parent = parent
        return obj

    layout = document["layout"]
    for key in ("siteBounds","buildingBounds"):
        layout[key] = ref(rectangle(key,layout[key]),"rect")
    for index, volume in enumerate(layout["interiorVolumes"]):
        volume["bounds"] = ref(rectangle("interior."+str(index),volume["bounds"]),"rect")
    authored_elevations = {item["id"]:item["elevation"] for item in layout["levels"]}
    for key,value in layout["anchors"].items():
        level = layout["anchorLevels"][key.removesuffix("Position")] if key in ("healingPosition", "suppliesPosition", "exitPosition") else 1 if key == "upperDiscovery" else 0
        layout["anchors"][key] = ref(point("anchor."+key,value,authored_elevations[level]),"point")
    for key,value in layout["areas"].items():
        level = layout["anchorLevels"][key.removesuffix("Area")] if key in ("healingArea", "suppliesArea", "exitArea") else 0
        layout["areas"][key] = ref(rectangle("area."+key,value,elevation=authored_elevations[level]),"rect")
    wall_owners = {}
    level_names = {-1:"cellar",0:"ground",1:"upper"}
    elevations = {item["id"]:item["elevation"] for item in layout["levels"]}
    for level in layout["levels"]:
        prefix = "level."+str(level["id"])
        elevation = level["elevation"]
        level["elevation"] = ref(point(prefix,[0,0],elevation),"elevation")
        level["floors"] = [ref(rectangle(prefix+".floor."+str(i),b,elevation=elevation),"rect") for i,b in enumerate(level["floors"])]
        for i,wall in enumerate(level["walls"]):
            suffix = level_names[level["id"]]+"."+str(i)
            base = objects.get("visual.environment.environment.wall-base."+suffix)
            parent = base.parent if base else None
            group = owner("wall."+suffix,parent)
            wall_owners[suffix] = group
            for part in ("wall-base.","wall-top."):
                obj = objects.get("visual.environment.environment."+part+suffix)
                if obj: preserve_parent(obj,group)
            obj = rectangle("collision.wall."+suffix,wall["bounds"],wall["height"],elevation,group)
            wall["bounds"],wall["height"] = ref(obj,"rect"),ref(obj,"height")
    gate = layout["gate"]
    gate_obj = rectangle("collision.gate",gate["bounds"],gate["height"])
    gate_owner = owner("gate")
    gate_visual = objects.get("visual.stage."+original["presentation"]["stage"]["bindings"]["shortcutDoor"])
    if gate_visual: preserve_parent(gate_visual,gate_owner)
    preserve_parent(gate_obj,gate_owner)
    gate["bounds"],gate["height"] = ref(gate_obj,"rect"),ref(gate_obj,"height")
    for stair in layout["stairs"]:
        group = owner("stair."+str(stair["id"]))
        visual = objects.get("visual.environment.environment.stair-group."+str(stair["id"]))
        if visual: preserve_parent(visual,group)
        a,b = stair["start"],stair["end"]
        stair["start"] = ref(point("stair."+str(stair["id"])+".start",a,elevations[stair["from"]],group),"point")
        stair["end"] = ref(point("stair."+str(stair["id"])+".end",b,elevations[stair["to"]],group),"point")
        width = stair["width"]
        width_obj = rectangle("stair."+str(stair["id"])+".width",[a[0]-width/2,min(a[1],b[1]),a[0]+width/2,max(a[1],b[1])],parent=group)
        stair["width"] = ref(width_obj,"widthX")
    for index, encounter in enumerate(layout["encounters"]):
        encounter["home"] = ref(point("encounter."+str(index)+".home",encounter["home"],elevations[encounter["level"]]),"point")
        encounter["activation"] = ref(rectangle("encounter."+str(index)+".activation",encounter["activation"]),"rect")
    for i,door in enumerate(layout["doorways"]):
        x,z = door["centre"]
        half_x,half_z = (door["width"]/2,0.02) if door["alongX"] else (0.02,door["width"]/2)
        obj = rectangle("door."+str(i),[x-half_x,z-half_z,x+half_x,z+half_z])
        door["centre"],door["width"] = ref(obj,"point"),ref(obj,"widthX" if door["alongX"] else "widthZ")

    # Every remaining cut/room/section bound becomes real marker geometry, linked to its
    # visual node when available. Nonspatial roles, references and order remain metadata.
    def presentation_markers(value,path,parent=None):
        if isinstance(value,list):
            return [presentation_markers(v,path+"."+str(i),parent) for i,v in enumerate(value)]
        if not isinstance(value,dict) or "$nodes" in value:
            return value
        result = dict(value)
        if "node" in value:
            parent = objects.get("visual.environment."+value["node"],parent)
        if "minimum" in value and "maximum" in value:
            obj = None
            if parent is not None:
                from export import world_bounds
                try:
                    low,high = world_bounds(parent)
                    if max(abs(a-b) for actual,expected in ((low,value["minimum"]),(high,value["maximum"])) for a,b in zip(actual,expected)) < 0.00002:
                        obj = parent
                except ValueError:
                    pass
            if obj is None:
                obj = marker(path,value["minimum"],value["maximum"],parent)
            result["minimum"],result["maximum"] = ref(obj,"minimum"),ref(obj,"maximum")
        for key,item in value.items():
            if key in ("minimum","maximum"):continue
            if key == "levels":
                result[key] = [ref(point(path+".plane."+str(i),[0,0],h,parent),"elevation") for i,h in enumerate(item)]
            elif key == "storey":
                result[key] = ref(point(path+".storey",[0,0],item,parent),"elevation")
            elif key == "capColour":
                obj = create("marker."+path+".cap-material","marker",[0.05,0.05,0.05],item)
                result[key] = ref(obj,"colour")
            else:
                result[key] = presentation_markers(item,path+"."+key,parent)
        return result
    document["presentation"] = presentation_markers(document["presentation"],"presentation")
    scene["ld_structure"] = json.dumps(document,sort_keys=True,separators=(",",":"))
    scene["ld_authoring_note"] = "Edit real meshes/markers; export explicitly. The one-time Swift bootstrap is not an ongoing source."
    bpy.context.view_layer.update()
    # Leave the editor focused on visual meshes; semantic volumes remain in their own collection.
    for obj in scene.objects:
        obj.select_set(False)
    bpy.context.preferences.filepaths.save_version = 0
    destination.parent.mkdir(parents=True,exist_ok=True)
    forget_local_paths(destination)
    bpy.ops.wm.save_as_mainfile(filepath=str(destination),check_existing=False,compress=True)
    print(json.dumps({"createdNewSource":True,"objects":len(objects),"bootstrapRetainedAsGeometry":False}))


if __name__ == "__main__":
    main()
