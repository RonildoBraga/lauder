"""Bounded connected-house authoring; explicit update, never export-time repair.

The footprint, elevations and stair openings are fixed references in this migration.
Only the internal partition height and hall doorway width are editable. Runtime
pieces remain separate because floor visibility and camera cutaways own them.
"""
import hashlib
import itertools
import json
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
COLLECTION = "House controls"
RECEIPT = "ld_house_shell"
PREFIX = "house.control."
FACES = [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]


def require(test, message):
    if not test:
        raise ValueError("House shell: " + message)


def packed(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


def digest(value):
    return hashlib.sha256(packed(value).encode()).hexdigest()


def producer():
    return hashlib.sha256(Path(__file__).read_bytes()).hexdigest()


def objects(scene):
    result = {}
    for obj in scene.objects:
        key = obj.get("ld_id")
        require(key not in result, "duplicate object identity: " + str(key))
        result[key] = obj
    return result


def bounds(obj):
    points = [C @ obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    return [min(p[a] for p in points) for a in range(3)] + [max(p[a] for p in points) for a in range(3)]


def box(rect, bottom, top):
    return [rect[0], bottom, rect[1], rect[2], top, rect[3]]


def difference(rect, hole):
    """Ordered rectangular partition, matching source slab and site ownership."""
    x0,z0,x1,z1 = rect
    a,b,c,d = hole
    return [[x0,z0,a,z1],[c,z0,x1,z1],[a,z0,c,b],[a,d,c,z1]]


def controls(scene):
    current = objects(scene)
    expected = {"footprint", "levels", "stairs", "partition-profile", "opening.hall"}
    found = {key[len(PREFIX):] for key in current if isinstance(key,str) and key.startswith(PREFIX)}
    require(found == expected, "missing or unexpected authoring controls")
    result={}
    for name in sorted(expected):
        obj=current[PREFIX+name]
        property_name="wall_height" if name=="partition-profile" else "width" if name=="opening.hall" else "reference"
        require(property_name in obj, "missing control property: "+name+"."+property_name)
        result[name]={property_name:obj[property_name]} if property_name != "reference" else json.loads(obj[property_name])
    return result



def plan(values):
    """Construct wall runs and slabs from shared footprint, opening and stair references."""
    footprint = values["footprint"]
    x0,z0,x1,z1 = footprint["bounds"]
    t = footprint["thickness"]
    levels = values["levels"]
    h = values["partition-profile"]["wall_height"]
    width = values["opening.hall"]["width"]
    require(type(h) in (int,float) and math.isfinite(h) and .8 <= h <= 2.8, "partition wall_height must be between 0.8 and 2.8")
    require(type(width) in (int,float) and math.isfinite(width) and 1.2 <= width <= 3.5, "hall width must be between 1.2 and 3.5")
    hall, service = footprint["partitions"]
    hall_z = footprint["hall_z"]
    gap0,gap1 = hall_z-width/2,hall_z+width/2
    entrance = footprint["entrance"]
    service_gap = footprint["service_gap"]
    walls = {"ground": [[x0,z0-t,x1,z0],[x0,z1,x1,z1+t],
                         [x1,z0,x1+t,entrance[0]],
                         [x0-t,z0,x0,service_gap[0]],[x0-t,service_gap[1],x0,z1],
                         [hall-t/2,z0,hall+t/2,gap0],[hall-t/2,gap1,hall+t/2,z1],
                         [service-t/2,z0,service+t/2,footprint["living_gap"][0]],
                         [service-t/2,footprint["living_gap"][1],service+t/2,z1]]}
    continuous = [[x0-t,z0-t,x0,z1+t],[x1,z0-t,x1+t,z1+t],[x0,z0-t,x1,z0],[x0,z1,x1,z1+t]]
    walls.update(upper=continuous,cellar=continuous)
    result = {}
    for floor,runs in walls.items():
        elevation = levels[floor]
        for offset,rect in enumerate(runs):
            index = offset+4 if floor == "ground" else offset
            height = h if floor == "ground" and index >= 9 else levels["wall_height"]
            suffix = floor+"."+str(index)
            for part,lo,hi in (("wall-base",elevation,elevation+.28),("wall-top",elevation+.28,elevation+height)):
                result["visual.environment.environment."+part+"."+suffix] = box(rect,lo,hi)
            result["marker.collision.wall."+suffix] = box(rect,elevation,elevation+height)
            if floor == "ground":
                strip=list(rect)
                axis=0 if rect[2]-rect[0] < rect[3]-rect[1] else 1
                centre=(rect[axis]+rect[axis+2])/2
                strip[axis],strip[axis+2]=centre-.0325,centre+.0325
                result["visual.environment.environment.cellar-context.wall."+str(index)] = box(strip,.0025,.0275)
    stairs = values["stairs"]
    upper_parts = difference(footprint["bounds"], stairs["upper_hole"])
    for i,rect in enumerate(upper_parts):
        result["visual.environment.environment.floor.upper.part"+str(i)] = box(rect,levels["upper"]-.19,levels["upper"]-.01)
        result["marker.level.1.floor."+str(i)] = box(rect,levels["upper"],levels["upper"]+.02)
    result["visual.environment.environment.floor.cellar.part0"] = box(footprint["bounds"],levels["cellar"]-.19,levels["cellar"]-.01)
    result["marker.level.-1.floor.0"] = box(footprint["bounds"],levels["cellar"],levels["cellar"]+.02)
    result["visual.environment.environment.roof.part0"] = box(footprint["bounds"],levels["upper"]+levels["wall_height"],levels["upper"]+levels["wall_height"]+.2)
    for i,rect in enumerate(difference(footprint["site"],stairs["cellar_hole"])):
        result["marker.level.0.floor."+str(i)] = box(rect,0,.02)
        inside=[max(rect[0],x0),max(rect[1],z0),min(rect[2],x1),min(rect[3],z1)]
        require(inside[0] < inside[2] and inside[1] < inside[3], "unsupported site/slab topology")
        result["visual.environment.environment.ground."+str(i)+".inside"] = box(inside,-.19,-.01)
        pieces=[]
        if rect[0]<x0:pieces.append([rect[0],rect[1],x0,rect[3]])
        if rect[2]>x1:pieces.append([x1,rect[1],rect[2],rect[3]])
        if rect[1]<z0:pieces.append([inside[0],rect[1],inside[2],z0])
        if rect[3]>z1:pieces.append([inside[0],z1,inside[2],rect[3]])
        for part,outer in enumerate(pieces):
            suffix="" if part==0 else "#"+str(part)
            result["visual.environment.environment.ground."+str(i)+".outside"+suffix] = box(outer,-.19,-.01)
    # Hall portal and its independent threshold/jamb meshes share the same gap.
    result["marker.door.1"] = box([hall-.02,gap0,hall+.02,gap1],0,.02)
    for part,rect,bottom,top in (
        (0,[hall-.15,gap1,hall+.15,gap1+.18],0,.22),
        (1,[hall+.145,gap1+.045,hall+.215,gap1+.135],.17,.25),
        (2,[hall-.15,gap0-.18,hall+.15,gap0],0,.22),
        (3,[hall+.145,gap0-.135,hall+.215,gap0-.045],.17,.25),
        (4,[hall-.075,gap0,hall+.075,gap1],-.0065,.0185)):
        result["visual.stage.dungeon.doorway.hall.part"+str(part)] = box(rect,bottom,top)
    return result


def state(obj):
    value = {"parent":obj.parent.get("ld_id") if obj.parent else None,
             "matrix":[list(row) for row in obj.matrix_world],
             "kind":obj.get("ld_kind"), "type":obj.type,"render":obj.hide_render,
             "roles":{key:obj[key] for key in ("ld_domain","ld_runtime_id","ld_index","ld_order","ld_name","ld_sprite_id") if key in obj}}
    if obj.type == "MESH":
        value.update(vertices=[list(v.co) for v in obj.data.vertices],faces=[list(p.vertices) for p in obj.data.polygons])
    return value


def geometry(scene, bindings):
    current=objects(scene)
    return digest({key:state(current[key]) if key in current else None for key in bindings})


def fixed_references(scene, current, bindings):
    """Keep every non-generated opening feature tied to its authored wall gap."""
    fixed={key for key in current if key in ("marker.siteBounds","marker.buildingBounds")
           or key.startswith(("marker.level.","marker.stair.","marker.door.",
                              "visual.environment.environment.stairs.","visual.environment.environment.tread.",
                              "owner.stair.","marker.interior."))}
    structure=json.loads(scene["ld_structure"])
    environment,stage=structure["presentation"]["environment"],structure["presentation"]["stage"]
    roots=["visual.stage."+identity for identity in stage["doorways"]]
    roots.append("visual.stage."+stage["bindings"]["shortcutDoor"])
    roots.append(structure["layout"]["gate"]["bounds"]["$object"])
    for opening in environment["openings"]:
        roots.extend("visual.environment."+identity for identity in opening.values())
    for key in roots:
        require(key in current, "missing fixed opening reference: "+key)
        obj=current[key]
        fixed.add(key)
        fixed.update(child["ld_id"] for child in obj.children_recursive)
        while obj.parent is not None:
            obj=obj.parent
            fixed.add(obj["ld_id"])
    return fixed-set(bindings)


def read_receipt(scene):
    require(RECEIPT in scene, "source has no shell controls; migrate it explicitly")
    receipt=json.loads(scene[RECEIPT])
    require(receipt["version"] == 1, "unsupported receipt")
    return receipt


def checked(scene, receipt):
    values=controls(scene)
    for name in ("footprint","levels","stairs"):
        require(values[name] == receipt["references"][name], name+" is a locked reference; this topology edit is unsupported")
    current=objects(scene)
    require(digest(scene["ld_structure"]) == receipt["structure"], "semantic ownership changed; migration is required")
    require(set(receipt["fixed"]) == fixed_references(scene,current,receipt["bindings"]),
            "fixed reference coverage changed; explicit migration is required")
    for key,expected in receipt["fixed"].items():
        require(key in current and state(current[key]) == expected, "fixed footprint/stair/reference changed: "+key)
    for name in ("footprint","levels","stairs","partition-profile","opening.hall"):
        obj=current[PREFIX+name]
        require(state(obj) == receipt["control_frames"][name], "control transforms/identities are fixed; edit only labelled numeric properties")
    planned=plan(values) # All validation precedes mutation.
    from export import mesh_box, check_transform, material
    missing=set(receipt["bindings"])-set(current)
    for key,binding in receipt["bindings"].items():
        obj=current.get(key)
        require(all(name in bpy.data.collections for name in binding["collections"]), "missing output collection: "+key)
        require(binding["material"] is None or binding["material"] in bpy.data.materials, "missing source material: "+key)
        require(not binding["parent"] or binding["parent"] in current or binding["parent"] in missing, "missing output parent: "+key)
        if obj is not None:
            require(sorted(c.name for c in obj.users_collection) == sorted(binding["collections"]),
                    "generated floor collection changed: "+key)
            require(obj.type == "MESH" and obj.data.users == 1 and not obj.modifiers and not obj.constraints,
                    "generated mesh must have one unconstrained owner: "+key)
            mesh_box(obj)
            check_transform(obj)
            require(max(abs(obj.matrix_world[r][c]-binding["rotation"][r][c]) for r in range(3) for c in range(3)) < .000002,
                    "generated rigid rotation changed: "+key)
            require([list(face.vertices) for face in obj.data.polygons] == [list(face) for face in FACES],
                    "generated box face order/winding changed: "+key)
            low=[min(v.co[a] for v in obj.data.vertices) for a in range(3)]
            high=[max(v.co[a] for v in obj.data.vertices) for a in range(3)]
            for vertex,(x,y,z) in zip(obj.data.vertices,itertools.product((0,1),repeat=3)):
                require(max(abs(vertex.co[a]-(high[a] if side else low[a])) for a,side in enumerate((1-x,z,y))) < .00001,
                        "generated box corner order changed: "+key)
            if obj.get("ld_kind") == "visual":material(obj)
            require(all(obj.get(prop) == value for prop,value in binding["properties"].items()), "generated identity/roles changed: "+key)
            parent=obj.parent.get("ld_id") if obj.parent else None
            require(parent == binding["parent"] or (parent is None and binding["parent"] in missing), "generated parent changed: "+key)
    for key,point in receipt["points"].items():
        require(key in current and current[key].type == "EMPTY", "missing derived cut plane: "+key)
        parent=current[key].parent.get("ld_id") if current[key].parent else None
        require(parent == point["parent"] or (parent is None and point["parent"] in missing), "derived plane parent changed: "+key)
    return values,planned


def validate_current(scene):
    if RECEIPT not in scene:
        require(not scene.get("ld_house_shell_required",False), "required receipt is missing")
        require(not any(str(o.get("ld_id","")).startswith(PREFIX) for o in scene.objects), "controls exist without a receipt")
        return # Older, explicitly supplied scratch sources remain exportable.
    receipt=read_receipt(scene)
    values,_=checked(scene,receipt)
    require(receipt["producer"] == producer(), "producer changed; run Update shell")
    require(receipt["controls"] == digest(values), "controls changed; run Update shell")
    require(receipt["geometry"] == geometry(scene,list(receipt["bindings"])+list(receipt["points"])), "generated geometry changed; run Update shell")


def update_shell(scene):
    receipt=read_receipt(scene)
    values,planned=checked(scene,receipt)
    current=objects(scene)
    # Dependent cutaway markers use the same full/top wall feature, not stale bounds.
    for key,recipe in receipt["dependents"].items():
        planned[key]=list(planned[recipe])
    created=set()
    def restore(key):
        if key in current:return current[key]
        binding=receipt["bindings"][key]
        mesh=bpy.data.meshes.new(binding["name"]+" mesh")
        obj=bpy.data.objects.new(binding["name"],mesh)
        for collection in binding["collections"]:bpy.data.collections[collection].objects.link(obj)
        for prop,value in binding["properties"].items():obj[prop]=value
        for prop,value in binding["display"].items():setattr(obj,prop,value)
        obj.rotation_mode=binding["rotation_mode"]
        obj.rotation_euler=binding["euler"]
        obj.rotation_quaternion=binding["quaternion"]
        if binding["material"]:obj.data.materials.append(bpy.data.materials[binding["material"]])
        current[key]=obj;created.add(key)
        return obj
    for key in receipt["bindings"]:restore(key)
    def depth(key):
        parent=receipt["bindings"][key]["parent"]
        return 1+depth(parent) if parent in receipt["bindings"] else 0
    for key in sorted(receipt["bindings"],key=depth):
        binding=receipt["bindings"][key]
        desired=planned[key]
        obj=current[key]
        expected_parent=current[binding["parent"]] if binding["parent"] else None
        if key not in created and obj.parent == expected_parent and max(abs(a-b) for a,b in zip(bounds(obj),desired)) < .00002:
            continue # Preserve source Float32 mesh/loop order, UVs and identity at parity.
        actual=desired
        rotation=Matrix(binding["rotation"])
        centre=Vector([(actual[a]+actual[a+3])/2+binding["centre_error"][a] for a in range(3)])
        world=rotation.to_4x4();world.translation=C.to_3x3() @ centre
        extent=rotation.inverted() @ C.to_3x3() @ Vector([actual[a+3]-actual[a] for a in range(3)])
        half=[abs(value)/2 for value in extent]
        local=[-half[a]+binding["local_error"][a] for a in range(3)]+[half[a]+binding["local_error"][a+3] for a in range(3)]
        # Original source topology uses runtime XYZ corner order after C conversion.
        vertices=[Vector((local[0] if x==1 else local[3],local[1] if z==0 else local[4],local[2] if y==0 else local[5]))
                  for x,y,z in itertools.product((0,1),repeat=3)]
        obj.data.clear_geometry();obj.data.from_pydata(vertices,[],FACES);obj.data.update()
        children=[(child,child.matrix_world.copy()) for child in obj.children_recursive]
        obj.parent=expected_parent
        obj.matrix_parent_inverse=Matrix(binding["parent_inverse"])
        parent_frame=expected_parent.matrix_world @ obj.matrix_parent_inverse if expected_parent else Matrix.Identity(4)
        obj.location=parent_frame.inverted() @ world.translation
        bpy.context.view_layer.update()
        for child,matrix in children:child.matrix_world=matrix
        obj.hide_select=True
        bpy.context.view_layer.update()
    for key,point in receipt["points"].items():
        obj=current[key];parent=current[point["parent"]]
        elevation=values["levels"][point["floor"]]+point["offset"]
        target=C @ Vector((point["horizontal"][0],elevation,point["horizontal"][1]))
        if obj.parent != parent or (obj.matrix_world.translation-target).length > .00002:
            obj.parent=parent;obj.matrix_parent_inverse=Matrix(point["parent_inverse"])
            obj.location=(parent.matrix_world @ obj.matrix_parent_inverse).inverted() @ target
    bpy.context.view_layer.update()
    receipt.update(producer=producer(),controls=digest(values),geometry=geometry(scene,list(receipt["bindings"])+list(receipt["points"])))
    scene[RECEIPT]=packed(receipt)


def migrate_controls(scene):
    require(RECEIPT not in scene, "source already migrated")
    current=objects(scene)
    require(not any(str(key).startswith(PREFIX) for key in current), "unexpected partial controls")
    def rect(key):
        b=bounds(current[key]);return [b[0],b[2],b[3],b[5]]
    def tidy(values):return [round(v,4) for v in values]
    def door(index):return rect("marker.door."+str(index))
    hall_rect=rect("marker.collision.wall.ground.9")
    service_rect=rect("marker.collision.wall.ground.11")
    footprint={"bounds":tidy(rect("marker.buildingBounds")),"site":tidy(rect("marker.siteBounds")),
               "thickness":round(rect("marker.collision.wall.ground.4")[3]-rect("marker.collision.wall.ground.4")[1],4),
               "partitions":tidy([(hall_rect[0]+hall_rect[2])/2,(service_rect[0]+service_rect[2])/2]),
               "hall_z":round((door(1)[1]+door(1)[3])/2,4),"entrance":tidy([door(0)[1],door(0)[3]]),
               "service_gap":tidy([door(3)[1],door(3)[3]]),"living_gap":tidy([door(2)[1],door(2)[3]])}
    elevations={name:round((C @ current["marker.level."+str(index)].matrix_world.translation)[1],4)
                for name,index in (("ground",0),("upper",1),("cellar",-1))}
    wall=bounds(current["marker.collision.wall.ground.9"])
    elevations["wall_height"]=round(wall[4]-wall[1],4)
    values={"footprint":footprint,"levels":elevations,
            "stairs":{"upper_hole":tidy(rect("marker.stair.0.width")),"cellar_hole":tidy(rect("marker.stair.1.width"))},
            "partition-profile":{"wall_height":elevations["wall_height"]},"opening.hall":{"width":round(door(1)[3]-door(1)[1],4)}}
    planned=plan(values)
    # Only semantic boxes exactly coincident with a generated feature are derived.
    dependents={}
    for key,obj in current.items():
        if key in planned or obj.type != "MESH" or obj.get("ld_kind") != "marker":continue
        actual=bounds(obj)
        matches=[(max(abs(a-b) for a,b in zip(actual,want)),feature) for feature,want in planned.items()]
        distance,feature=min(matches)
        if distance < .00002 and (feature.startswith("marker.collision.wall.") or ".wall-top." in feature):
            dependents[key]=feature
    for key,feature in dependents.items():planned[key]=list(planned[feature])
    bindings={}
    for key,want in planned.items():
        require(key in current, "missing baseline feature: "+key)
        obj=current[key];actual=bounds(obj)
        require(max(abs(a-b) for a,b in zip(actual,want)) < .00002, "baseline differs from structural plan: "+key+" "+str(actual)+" != "+str(want))
        require(obj.type == "MESH" and obj.data.users == 1, "baseline shared/unsupported mesh: "+key)
        rotation=obj.matrix_world.to_3x3()
        centre=C.to_3x3() @ obj.matrix_world.translation
        extent=rotation.inverted() @ C.to_3x3() @ Vector([want[a+3]-want[a] for a in range(3)])
        half=[abs(value)/2 for value in extent]
        local=[min(v.co[a] for v in obj.data.vertices) for a in range(3)]+[max(v.co[a] for v in obj.data.vertices) for a in range(3)]
        error=[local[a]+half[a] for a in range(3)]+[local[a+3]-half[a] for a in range(3)]
        require(max(abs(v) for v in error) < .00002, "unsupported source mesh origin: "+key)
        bindings[key]={"name":obj.name,"parent":obj.parent.get("ld_id") if obj.parent else None,
                       "collections":[c.name for c in obj.users_collection],
                       "properties":{k:obj[k] for k in obj.keys()},
                       "display":{key:list(getattr(obj,key)) if key == "color" else getattr(obj,key) for key in ("hide_render","display_type","show_wire","show_all_edges","show_in_front","color")},
                       "material":obj.data.materials[0].name if obj.data.materials else None,
                       "rotation":[list(row) for row in rotation],
                       "rotation_mode":obj.rotation_mode,"euler":list(obj.rotation_euler),"quaternion":list(obj.rotation_quaternion),
                       "parent_inverse":[list(row) for row in obj.matrix_parent_inverse],
                       "centre_error":[centre[a]-(want[a]+want[a+3])/2 for a in range(3)],"local_error":error}
    points={}
    for key,obj in current.items():
        if obj.type != "EMPTY" or obj.get("ld_kind") != "marker" or obj.parent is None or obj.parent.get("ld_id") not in bindings:continue
        position=C @ obj.matrix_world.translation
        floor,offset=min(((floor,offset) for floor in ("cellar","ground","upper") for offset in (0,.28)),
                         key=lambda item:abs(position[1]-values["levels"][item[0]]-item[1]))
        require(abs(position[1]-values["levels"][floor]-offset) < .00002,"unsupported derived plane: "+key)
        points[key]={"parent":obj.parent["ld_id"],"parent_inverse":[list(row) for row in obj.matrix_parent_inverse],"floor":floor,"offset":offset,"horizontal":[position[0],position[2]]}
    collection=bpy.data.collections.new(COLLECTION);scene.collection.children.link(collection)
    collection.hide_render=True
    collection["ld_kind"]="house-shell-controls"
    for name,value in values.items():
        obj=bpy.data.objects.new("House | "+name,None);collection.objects.link(obj)
        obj["ld_id"]=PREFIX+name;obj["ld_kind"]="shell-control";obj.hide_render=True
        obj.empty_display_type="PLAIN_AXES";obj.empty_display_size=.3
        obj["editable"] = name in ("partition-profile","opening.hall")
        if name in ("footprint","levels","stairs"):
            obj["reference"]=packed(value);obj["note"]="Locked reference: changing footprint, storeys or stair layout is unsupported."
        else:
            for prop,number in value.items():
                obj[prop]=number
                low,high=(.8,2.8) if prop=="wall_height" else (1.2,3.5)
                obj.id_properties_ui(prop).update(min=low,max=high,description="Edit, then run Update house shell explicitly")
            obj["note"]="Internal partition height only" if name=="partition-profile" else "Hall opening width; centre and axis fixed"
    frames={name:state(bpy.data.objects.get("House | "+name)) for name in values}
    receipt={"version":1,"producer":producer(),"references":{key:values[key] for key in ("footprint","levels","stairs")},
             "structure":digest(scene["ld_structure"]),
             "fixed":{key:state(current[key]) for key in sorted(fixed_references(scene,current,bindings))},
             "control_frames":frames,"bindings":bindings,"points":points,"dependents":dependents,"controls":digest(values)}
    for key in bindings:current[key].hide_select=True
    receipt["geometry"]=geometry(scene,list(bindings)+list(points));scene[RECEIPT]=packed(receipt)
    scene["ld_house_shell_required"]=True
    scene["ld_authoring_note"]="Edit House controls, then Update house shell. Generated pieces retain floor/cutaway ownership; footprint/storeys/stairs are locked references."


def control(scene, name):
    obj=next((obj for obj in scene.objects if obj.get("ld_id") == PREFIX+name),None)
    require(obj is not None and obj.get("ld_kind") == "shell-control", "missing control: "+name)
    return obj


def evaluated(function):
    def call(scene):
        from export import complete_scene
        with complete_scene():
            return function(scene)
    return call


migrate_controls=evaluated(migrate_controls)
update_shell=evaluated(update_shell)
validate_current=evaluated(validate_current)
