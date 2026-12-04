"""Bounded orthogonal wall volume -> exact delivery boxes, never a second editable layout.

The connected source is the authority. Grid cells are classified from its evaluated
surface; matching occupied vertical profiles merge into rectangular columns. This
keeps existing box export, sprite capture and selective cutaway owners unchanged.
"""
import hashlib
import itertools
import json
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
SOURCE = "authoring.house.exterior-shell"
COLLECTION = "Exterior shell - generated delivery"
RECEIPT = "ld_exterior_shell"
GENERATED = "ld_exterior_generated"
BASE = .28
EPS = .00002
FACES = [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]


def require(test, message):
    if not test:
        raise ValueError("Exterior shell: " + message)


def packed(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


def digest(value):
    return hashlib.sha256(packed(value).encode()).hexdigest()


def producer():
    return hashlib.sha256(Path(__file__).read_bytes()).hexdigest()


def static_owner(obj):
    """Keep the authored and derived surfaces within the same flat primitive contract."""
    require(not obj.modifiers and not obj.constraints, "mesh owners must not have modifiers or constraints: "+obj.name)
    if obj.type == "MESH":
        require(obj.data.shape_keys is None, "mesh owners must not have shape keys: "+obj.name)
        require(all(slot.link == "DATA" for slot in obj.material_slots), "mesh owners require DATA-linked material slots: "+obj.name)
        require(not any(face.use_smooth for face in obj.data.polygons), "mesh owners require flat shading: "+obj.name)
        require(not obj.data.has_custom_normals, "mesh owners must not have custom split normals: "+obj.name)


def source(scene):
    found = [obj for obj in scene.objects if obj.get("ld_id") == SOURCE]
    require(len(found) == 1, "exactly one authored wall volume is required")
    obj = found[0]
    require(obj.type == "MESH" and obj.data.users == 1, "retain one mesh owner before Update shell")
    static_owner(obj)
    require(obj.get("ld_kind") == "wall-shell" and "ld_sprite_id" not in obj and not obj.hide_render,
            "authoring wall must remain renderable and outside runtime visual enumeration")
    return obj


def material_names(obj):
    require(len(obj.data.materials) == 2 and all(obj.data.materials), "retain the base and wall source material slots")
    from export import material
    # The ordinary primitive material contract also applies to the authored skin.
    for mat in obj.data.materials:
        proxy = type("MaterialOwner", (), {"material_slots":[type("Slot", (), {"material":mat})()],"name":obj.name})()
        material(proxy)
    return [mat.name for mat in obj.data.materials]


def evaluated_surface(obj):
    """Reject nonorthogonal, disconnected, open or inward-facing authored volumes."""
    from export import check_transform
    check_transform(obj)
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    try:
        vertices = [tuple(round(v, 5) for v in (C @ obj.matrix_world @ point.co)) for point in mesh.vertices]
        faces = [tuple(poly.vertices) for poly in mesh.polygons]
        require(vertices and faces and len(vertices) <= 4096, "empty or over-budget wall mesh")
        bm = bmesh.new()
        try:
            bm.from_mesh(mesh)
            bm.verts.ensure_lookup_table()
            require(all(edge.is_manifold and edge.is_contiguous for edge in bm.edges), "wall mesh must be closed and consistently wound")
            seen = {bm.verts[0]} if bm.verts else set()
            pending = list(seen)
            while pending:
                for edge in pending.pop().link_edges:
                    for vertex in edge.verts:
                        if vertex not in seen:
                            seen.add(vertex); pending.append(vertex)
            require(len(seen) == len(bm.verts), "wall mesh must have one connected component")
            volume = bm.calc_volume(signed=True)
            require(volume > 0, "wall mesh must enclose positive outward-wound volume")
        finally:
            bm.free()
        for face in faces:
            require(len(face) >= 3, "degenerate wall polygon")
            points = [vertices[i] for i in face]
            constant = [axis for axis in range(3) if max(p[axis] for p in points)-min(p[axis] for p in points) < EPS]
            require(len(constant) == 1, "all wall faces must be axis-aligned planes")
            for a,b in zip(points, points[1:]+points[:1]):
                require(sum(abs(x-y)>EPS for x,y in zip(a,b)) == 1, "all wall edges must remain orthogonal")
        return vertices, faces, volume
    finally:
        obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()


def intervals(indices, coordinates):
    result = []
    for _,group in itertools.groupby(enumerate(indices), lambda row:row[1]-row[0]):
        run = [row[1] for row in group]
        result.append((coordinates[run[0]], coordinates[run[-1]+1]))
    return tuple(result)


def columns(profiles, xs, zs):
    """Deterministic, nonoverlapping greedy XZ cover, preserving complete Y profiles."""
    remaining = dict(profiles)
    result = []
    while remaining:
        i,k = min(remaining)
        profile = remaining[i,k]
        end_i = i+1
        while remaining.get((end_i,k)) == profile:
            end_i += 1
        end_k = k+1
        while all(remaining.get((a,end_k)) == profile for a in range(i,end_i)):
            end_k += 1
        for a,b in itertools.product(range(i,end_i),range(k,end_k)):
            del remaining[a,b]
        result.append(([xs[i],zs[k],xs[end_i],zs[end_k]],profile))
    return result


def decompose(scene):
    obj = source(scene)
    materials = material_names(obj)
    vertices,faces,volume = evaluated_surface(obj)
    axes = [sorted({v[a] for v in vertices} | ({BASE} if a == 1 else set())) for a in range(3)]
    require(all(2 <= len(axis) <= 64 for axis in axes)
            and math.prod(len(axis)-1 for axis in axes) <= 30000, "orthogonal coordinate grid exceeds bounded authoring budget")
    xs,ys,zs = axes
    require([axis[0] for axis in axes]+[axis[-1] for axis in axes] == [-18.3,0.0,-7.3,2.3,2.8,2.3],
            "20 x 9 m interior footprint, .3 m thickness and 2.8 m wall height are fixed")
    tree = BVHTree.FromPolygons([Vector(v) for v in vertices], faces, all_triangles=False, epsilon=0)
    def inside(point):
        origin = Vector(point)
        hits = 0
        for _ in range(128):
            hit,_,_,_ = tree.ray_cast(origin, Vector((1,0,0)), 64)
            if hit is None:
                return hits % 2 == 1
            hits += 1
            origin = hit + Vector((.00001,0,0))
        raise ValueError("Exterior shell: excessive surface intersections")
    solid = set()
    for i,j,k in itertools.product(range(len(xs)-1),range(len(ys)-1),range(len(zs)-1)):
        if inside(((xs[i]+xs[i+1])/2,(ys[j]+ys[j+1])/2,(zs[k]+zs[k+1])/2)):
            solid.add((i,j,k))
    cell_volume = sum((xs[i+1]-xs[i])*(ys[j+1]-ys[j])*(zs[k+1]-zs[k]) for i,j,k in solid)
    require(abs(cell_volume-volume) < .0005, "grid occupancy does not exactly reproduce the authored volume")
    # The source has one primitive material per explicit base/upper region. Slots
    # are shared with derived boxes, so recolouring cannot silently diverge.
    for polygon,face in zip(obj.data.polygons,faces):
        low,high = min(vertices[v][1] for v in face),max(vertices[v][1] for v in face)
        require(not (low < BASE-EPS and high > BASE+EPS), "split faces at the base material boundary before Update house shell")
        expected = 0 if high <= BASE+EPS else 1
        require(polygon.material_index == expected, "retain base/upper face material ownership; split faces at the cut height")
    profiles = {}
    voids = set()
    for i,k in itertools.product(range(len(xs)-1),range(len(zs)-1)):
        x,z = (xs[i]+xs[i+1])/2,(zs[k]+zs[k+1])/2
        perimeter = not (-18 < x < 2 and -7 < z < 2)
        occupied = [j for j in range(len(ys)-1) if (i,j,k) in solid]
        require(perimeter or not occupied, "exterior authoring mesh must not add interior walls")
        if occupied:
            profiles[i,k] = intervals(occupied,ys)
        if perimeter:
            voids.update((i,j,k) for j in range(len(ys)-1) if (i,j,k) not in solid)
    # Connected missing wall cells are real apertures, not separate editable markers.
    openings = []
    while voids:
        pending = [min(voids)]; component = set(pending); voids.remove(pending[0])
        while pending:
            cell = pending.pop()
            for axis,step in itertools.product(range(3),(-1,1)):
                neighbour = tuple(v+(step if n==axis else 0) for n,v in enumerate(cell))
                if neighbour in voids:
                    voids.remove(neighbour);component.add(neighbour);pending.append(neighbour)
        lo = [axes[a][min(c[a] for c in component)] for a in range(3)]
        hi = [axes[a][max(c[a] for c in component)+1] for a in range(3)]
        actual = sum(math.prod(axes[a][c[a]+1]-axes[a][c[a]] for a in range(3)) for c in component)
        require(abs(actual-math.prod(b-a for a,b in zip(lo,hi))) < EPS, "apertures must be rectangular through-wall holes")
        openings.append(lo+hi)
    doors = sorted(h for h in openings if h[1] == 0)
    require(doors == [[-18.3,0,-4.5,-18,2.2,-1.5],[2,0,-.5,2.3,2.2,2]], "preserve both walkable 2.2 m door openings")
    windows = sorted(h for h in openings if h[1] > 0)
    require(len(windows) == 2 and all(h[2] == -7.3 and h[5] == -7 and .9 <= h[1] < h[4] <= 2.3
                                     and .5 <= h[3]-h[0] <= 3 for h in windows),
            "retain two rectangular north windows with blocking sills >= .9 m")
    # Ground-contact occupancy must match the fixed doors and exterior collision
    # projection. Windows are never navigation portals, even when resized.
    low = [(rect,profile) for rect,profile in columns(profiles,xs,zs) if profile[0][0] == 0]
    expected_area = 20.6*.3*2 + .3*(9-2.5) + .3*(9-3)
    actual_area = sum((r[2]-r[0])*(r[3]-r[1]) for r,_ in low)
    require(abs(actual_area-expected_area) < .0001, "wall base no longer matches the fixed collision/door projection")
    boxes = []
    for rect,profile in columns(profiles,xs,zs):
        for bottom,top in profile:
            for lo,hi in ((bottom,min(top,BASE)),(max(bottom,BASE),top)):
                if hi-lo > EPS:
                    boxes.append([rect[0],lo,rect[1],rect[2],hi,rect[3]])
    return {"boxes":sorted(boxes),"windows":windows,"materials":materials,
            "surface":digest({"vertices":vertices,"faces":faces,"materials":materials}),
            "volume":round(cell_volume,6)}


def object_state(obj):
    static_owner(obj)
    if obj.type == "MESH":
        require(all(face.material_index == 0 for face in obj.data.polygons), "generated faces must use their single material slot: "+obj.name)
    from shell import state
    value = state(obj)
    value["material"] = [mat.name if mat else None for mat in obj.data.materials] if obj.type == "MESH" else []
    value["collections"] = sorted(c.name for c in obj.users_collection)
    value["selectionLocked"] = obj.hide_select
    return value


def current_delivery(scene):
    return {obj["ld_id"]:object_state(obj) for obj in scene.objects if obj.get(GENERATED)}


def check_update(scene):
    if RECEIPT not in scene:
        return None
    receipt = json.loads(scene[RECEIPT])
    require(receipt.get("version") == 1, "unsupported delivery receipt")
    require(digest(current_delivery(scene)) == receipt["delivery"], "generated cache changed; restore it before updating the authored mesh")
    result = decompose(scene)
    return result


def validate_current(scene):
    if RECEIPT not in scene:
        require(not scene.get("ld_exterior_shell_required"), "required connected wall receipt is missing")
        return
    result = check_update(scene)
    receipt = json.loads(scene[RECEIPT])
    require(receipt.get("producer") == producer(), "producer changed; run Update house shell")
    require(result["surface"] == receipt["surface"], "authored wall changed; run Update house shell")
    expected = {tuple(row) for row in result["boxes"]}
    from shell import bounds
    actual = {tuple(round(v,5) for v in bounds(obj)) for obj in scene.objects
              if obj.get(GENERATED) and obj.get("ld_kind") == "visual" and obj.get("ld_sprite_id")}
    require(expected == actual, "delivery boxes differ from the actual authored mesh")
    names = result["materials"]
    for obj in scene.objects:
        if obj.get(GENERATED) and obj.get("ld_sprite_id"):
            material = names[0 if bounds(obj)[4] <= BASE+EPS else 1]
            require(obj.data.materials[0] == bpy.data.materials[material], "delivery material differs from authored skin")


def box_object(scene, identity, bounds, collection, material=None, runtime=None, index=0):
    low,high = bounds[:3],bounds[3:]
    centre = Vector([(a+b)/2 for a,b in zip(low,high)])
    vertices = [C.to_3x3() @ Vector([(b-a)*(s-.5) for a,b,s in zip(low,high,corner)])
                for corner in itertools.product((0,1),repeat=3)]
    mesh = bpy.data.meshes.new(identity+" mesh")
    mesh.from_pydata(vertices,[],FACES);mesh.update()
    obj = bpy.data.objects.new(identity,mesh);collection.objects.link(obj)
    obj["ld_id"],obj["ld_kind"],obj[GENERATED] = identity,"visual" if runtime else "marker",True
    obj.location = C.to_3x3() @ centre
    obj.hide_select=True
    obj.hide_render = runtime is None
    if material:
        mesh.materials.append(material)
    if runtime:
        obj["ld_domain"],obj["ld_runtime_id"] = "environment",runtime
        obj["ld_index"],obj["ld_order"],obj["ld_name"] = index,index,runtime
    else:
        obj.display_type="WIRE"
    return obj


def ref(obj, value):
    return {"$object":obj["ld_id"],"value":value}


def bounds_ref(obj):
    return {key:ref(obj,key) for key in ("minimum","maximum")}


def update(scene, prepared=None, force=False):
    if RECEIPT not in scene and not force:
        return
    result = prepared or decompose(scene)
    receipt = json.loads(scene[RECEIPT]) if RECEIPT in scene else {}
    if not force and receipt.get("surface") == result["surface"] and receipt.get("producer") == producer():
        return
    # All supported source validation has completed before any cache mutation.
    old_nodes = {obj.get("ld_runtime_id") for obj in scene.objects if obj.get(GENERATED)}
    old_objects = {obj["ld_id"] for obj in scene.objects if obj.get(GENERATED)}
    for obj in list(scene.objects):
        if obj.get(GENERATED):
            data=obj.data;bpy.data.objects.remove(obj,do_unlink=True)
            if data and data.users == 0:bpy.data.meshes.remove(data)
    collection = bpy.data.collections.get(COLLECTION)
    if collection is None:
        collection = bpy.data.collections.new(COLLECTION)
        bpy.data.collections["World visual meshes"].children.link(collection)
    collection.hide_viewport=False;collection.hide_render=True
    collection["note"]="Generated from the connected wall mesh by Update house shell; never edit delivery boxes"
    structure=json.loads(scene["ld_structure"])
    env=structure["presentation"]["environment"]
    env["section"]["pieces"]=[p for p in env["section"]["pieces"] if p["node"] not in old_nodes]
    env["wallTops"]=[p for p in env["wallTops"] if p["node"] not in old_nodes]
    definition=env["section"]["definition"]
    definition["occluders"]=[p for p in definition["occluders"]
                              if p["minimum"]["$object"] not in old_objects]
    current={obj.get("ld_id"):obj for obj in scene.objects}
    wall_parent=current["visual.environment.environment.walls.ground"]
    plane={"$object":"marker.presentation.environment.section.definition.plane.0","value":"elevation"}
    storey={"$object":"marker.level.0","value":"elevation"}
    index=1000
    for number,extent in enumerate(result["boxes"]):
        is_base=extent[4] <= BASE+EPS
        runtime="environment.shell."+("base." if is_base else "upper.")+str(number)
        mat=bpy.data.materials[result["materials"][0 if is_base else 1]]
        obj=box_object(scene,"visual.environment."+runtime,extent,collection,mat,runtime,index);index+=1
        obj.parent=wall_parent;obj["ld_sprite_id"]=runtime
        env["section"]["pieces"].append({"node":runtime,"role":"exterior","storey":storey,**bounds_ref(obj)})
        definition["occluders"].append(bounds_ref(obj))
        if not is_base:
            cut_extent=list(extent);cut_extent[1]=0
            cut=box_object(scene,"generated.exterior.cut."+str(number),cut_extent,collection)
            env["wallTops"].append({"node":runtime,"building":True,"exterior":True,**bounds_ref(obj),
                                     "cut":{**bounds_ref(cut),"levels":[plane],"occluders":[bounds_ref(obj)]}})
    helpers=bpy.data.collections["Presentation helpers"]
    # One opaque, nonphysical camera seal per actual aperture. It is deliberately
    # absent from navigation doorways and from the physical lighting collection.
    seal_material=bpy.data.materials.get("House window camera seal")
    if seal_material is None:
        seal_material=bpy.data.materials.new("House window camera seal");seal_material.use_nodes=True
        seal_material["ld_unlit"]=True;seal_material.diffuse_color=(.006,.008,.012,1)
        nodes=seal_material.node_tree.nodes;nodes.clear()
        shader=nodes.new("ShaderNodeEmission");shader.inputs["Color"].default_value=(.006,.008,.012,1)
        shader.inputs["Strength"].default_value=1
        out=nodes.new("ShaderNodeOutputMaterial");seal_material.node_tree.links.new(shader.outputs[0],out.inputs["Surface"])
    for name,opening in zip(("window-rear","window-workshop"),result["windows"]):
        extent=list(opening);extent[2]=-7.17;extent[5]=-7.13
        runtime="environment.section.house.opening."+name
        obj=box_object(scene,"visual.environment."+runtime,extent,helpers,seal_material,runtime,index);index+=1
        obj.hide_render=True # Match existing camera helpers; runtime controller enables it outside.
        env["section"]["pieces"].append({"node":runtime,"role":"opening","storey":storey,**bounds_ref(obj)})
    bpy.context.view_layer.update()
    scene["ld_structure"]=packed(structure)
    scene[RECEIPT]=packed({"version":1,"producer":producer(),"surface":result["surface"],"delivery":digest(current_delivery(scene))})
    scene["ld_exterior_shell_required"]=True
    collection.hide_viewport=True


