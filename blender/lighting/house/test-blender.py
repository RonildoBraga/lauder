"""Read-only checks for the linked saved rig and derived surface ownership."""
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bake
import contract

root = contract.ROOT
before = {name: contract.sha(root/name) for name in [contract.SOURCE, *contract.INPUTS]}
bpy.ops.wm.open_mainfile(filepath=str(root/contract.SOURCE), load_ui=False)
assert bpy.app.background
assert len(bpy.data.libraries) == 1
library = bpy.data.libraries[0]
assert library.filepath.startswith('//'), 'Rig must not store an absolute checkout path'
assert Path(bpy.path.abspath(library.filepath)).resolve() == root/contract.HOUSE
assert not library.is_missing
assert all(obj.library is not None for obj in bpy.context.scene.objects if obj.type == 'MESH')
metadata, lamps = bake.source_lights(bpy.context.scene)
assert len(lamps) == 6 and metadata['nativeExposure'] == 2
assert bpy.context.scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value == 0
world = json.loads((root/contract.WORLD).read_text())
for height, zone in [(-1.5, 'cellar'), (1.5, 'ground'), (4.5, 'upper')]:
    assert bake.zone_for(Vector((-17.99, height, -2)), Vector((-1, 0, 0)), world) == 'outside'
    assert bake.zone_for(Vector((-18.01, height, -2)), Vector((1, 0, 0)), world) == zone
assert bake.zone_for(Vector((-8, -.01, -2)), Vector((0, 1, 0)), world) == 'ground'
assert bake.zone_for(Vector((-8, -.19, -2)), Vector((0, -1, 0)), world) == 'cellar'
assert bake.zone_for(Vector((-8, 2.99, -2)), Vector((0, 1, 0)), world) == 'upper'
assert bake.zone_for(Vector((-8, 2.81, -2)), Vector((0, -1, 0)), world) == 'ground'
objects = {(o.get('ld_domain'), o.get('ld_runtime_id')): o for o in bpy.context.scene.objects
           if o.get('ld_kind') == 'visual' and o.type == 'MESH'}
assert set(contract.expected_owners(world)) <= set(objects)
transforms = {}
for key in contract.expected_owners(world):
    obj = objects[key]
    assert not obj.data.uv_layers, 'Canonical geometry unexpectedly gained derived lightmap UVs'
    matrix = bake.authored_world(obj, transforms)
    assert len(bake.object_triangles(obj, matrix, world)) == 12
assert before == {name: contract.sha(root/name) for name in before}
print('House rig: linked source, six lights, floor ownership, all box faces and unchanged sources verified')
