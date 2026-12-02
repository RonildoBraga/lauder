#!/usr/bin/env python3
"""Independent saved-object edit/export controls, using a separate headless scratch process."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
from level import SOURCE, require, sha


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / SOURCE,
                        help="Copy this candidate source into an owned scratch directory")
    source = parser.parse_args().source.resolve()
    before = sha(source)
    folder = Path(tempfile.mkdtemp(prefix="world-source-test-", dir=ROOT / ".local"))
    scratch_source = folder / "control.blend"
    shutil.copyfile(source, scratch_source)
    script = folder / "probe.py"
    script.write_text('''import bpy,json,sys
from pathlib import Path
root=Path(ROOT_VALUE)
folder=Path(FOLDER_VALUE)
sys.path.insert(0,str(root/'blender/levels/house'))
sys.path.insert(0,str(root/'blender/scripts'))
from export import read_scene
from lighting.candle import read_blender as candle_profile
from level import canonical
from privacy import forget_local_paths
source=folder/'control.blend'
def load():bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False)
def find(identity):return next(o for o in bpy.context.scene.objects if o.get('ld_id')==identity)
load()
baseline=read_scene()
scene=bpy.context.scene
checks=[]
world=scene.collection.children['World visual meshes']
assert set(scene.collection.children.keys())=={'World visual meshes','Semantic markers - wire','Lighting','House controls'}
assert set(scene.collection.children['Lighting'].children.keys())=={'Candle pilot'}
assert candle_profile(scene) is not None
assert set(world.children.keys())=={'Outdoors','Cellar','Ground floor','Upper floor','Roof','Stairs and connections','Presentation helpers'}
assert set(world.children['Stairs and connections'].children.keys())=={'Cellar to ground stairs','Ground to upper stairs'}
assert all(not world.children[name].children for name in ('Outdoors','Cellar','Ground floor','Upper floor','Roof','Presentation helpers'))
assert scene.collection.children['Semantic markers - wire'].hide_viewport
assert world.children['Presentation helpers'].hide_viewport
checks.append('saved floor Collections and hidden helper groups match authoring contract')
footprint=baseline['layout']['buildingBounds']
assert all(volume['bounds']==footprint for volume in baseline['layout']['interiorVolumes'])
assert not any(obj.get('ld_id') in ('visual.environment.environment.roof.part1','visual.environment.environment.roof.part2') for obj in scene.objects)
checks.append('cellar and upper share the ground interior footprint and obsolete lower roofs are absent')
presets={'All levels':{'Outdoors','Cellar','Ground floor','Upper floor','Roof','Cellar to ground stairs','Ground to upper stairs'},
         'Cellar only':{'Cellar','Cellar to ground stairs'},
         'Ground only':{'Ground floor','Cellar to ground stairs','Ground to upper stairs'},
         'Upper only':{'Upper floor','Ground to upper stairs'}}
assert list(scene.view_layers.keys())==list(presets) and bpy.context.view_layer.name=='All levels'
def editor_state():
 def layer_flags(item):return [(item.name,item.exclude,item.hide_viewport)]+[row for child in item.children for row in layer_flags(child)]
 scene=bpy.context.scene
 layer=bpy.context.view_layer
 return (layer.name,[(c.name,c.hide_viewport,c.hide_render) for c in bpy.data.collections],layer_flags(layer.layer_collection),
         [(o.name,o.parent.name if o.parent else None,tuple(tuple(row) for row in o.matrix_basis),o.hide_render,o.hide_viewport,o.hide_get(view_layer=layer)) for o in scene.objects])
for name,visible in presets.items():
 bpy.context.window.view_layer=scene.view_layers[name]
 bpy.context.view_layer.update()
 assert all(find(identity).visible_get(view_layer=bpy.context.view_layer) for identity in ('lighting.key','lighting.fill','lighting.candle.0','lighting.candle.1'))
 for collection in bpy.data.collections:
  if collection.name in set.union(*presets.values())|{'Presentation helpers','Semantic markers - wire'}:
   for obj in collection.objects:
    if collection.name not in ('Presentation helpers','Semantic markers - wire') and obj.hide_render:continue
    assert obj.visible_get(view_layer=bpy.context.view_layer)==(collection.name in visible),(name,collection.name,obj.name)
 state=editor_state()
 assert read_scene()==baseline,name+' changed exported runtime data'
 assert editor_state()==state,name+' changed editor isolation, object parents or transforms'
bpy.context.window.view_layer=scene.view_layers['All levels']
checks.append('saved All levels and three isolation presets show exactly their physical Collections')
checks.append('all saved inspection presets preserve runtime export and editor state')
load()
lamp=find('lighting.key')
lamp.data.energy=4.1
lamp.data.color=(.8,.4,.2)
lamp.rotation_euler.z+=.2
bpy.context.view_layer.update()
lit=read_scene()
assert lit['lighting']!=baseline['lighting']
assert {k:v for k,v in lit.items() if k!='lighting'}=={k:v for k,v in baseline.items() if k!='lighting'}
checks.append('actual lamp edits change only exported lighting')
load()
before=candle_profile(bpy.context.scene)
find('lighting.candle.0').data.energy*=1.25
assert candle_profile(bpy.context.scene)!=before and read_scene()==baseline
checks.append('actual candle energy edits change the pilot export without changing geometry or the sunset profile')
load()
base=find('visual.environment.environment.wall-base.ground.6')
shader=next(n for n in base.data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
shader.inputs['Base Color'].default_value[0]=0.25
bpy.context.view_layer.update()
edited=folder/'edited-material.blend'
forget_local_paths(edited)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(edited),check_existing=False,compress=True)
bpy.ops.wm.open_mainfile(filepath=str(edited),load_ui=False)
actual=read_scene()
assert actual['layout']==baseline['layout']
for domain in ('environment','stage'):
 for a,b in zip(baseline['presentation'][domain]['nodes'],actual['presentation'][domain]['nodes']):
  assert {k:v for k,v in a.items() if k!='box'}=={k:v for k,v in b.items() if k!='box'}
  if a['box'] is not None:
   assert {k:v for k,v in a['box'].items() if k!='colour'}=={k:v for k,v in b['box'].items() if k!='colour'}
colour=next(n for n in actual['presentation']['environment']['nodes'] if n['id']=='environment.wall-base.ground.6')['box']['colour'][0]
assert abs(colour-0.53709873)<0.00001
(folder/'edited-level.json').write_bytes(canonical(actual))
checks+=['saved material edit preserves generated geometry and ownership','shader edit changes exported material RGB']
def refuse(label,mutation):
 load();mutation();bpy.context.view_layer.update()
 state=editor_state()
 try:read_scene()
 except ValueError:
  assert editor_state()==state,label+' changed editor state on rejection'
  checks.append(label);return
 raise AssertionError('invalid saved-object state accepted: '+label)
refuse('manual generated wall-owner move requires explicit Update shell',lambda:setattr(find('owner.wall.ground.6').location,'x',find('owner.wall.ground.6').location.x-0.125))
for pickup in ('healing','supplies'):
 refuse(pickup+' anchor vertical mismatch rejected',lambda pickup=pickup:setattr(find('marker.anchor.'+pickup+'Position').location,'z',find('marker.anchor.'+pickup+'Position').location.z+1))
 refuse(pickup+' area vertical mismatch rejected',lambda pickup=pickup:setattr(find('marker.area.'+pickup+'Area').location,'z',find('marker.area.'+pickup+'Area').location.z+1))
 role='healing.available' if pickup=='healing' else 'supplies.available'
 refuse(pickup+' visual on wrong floor rejected',lambda role=role:setattr(find('visual.stage.dungeon.'+role).location,'z',find('visual.stage.dungeon.'+role).location.z+1))
refuse('duplicate stable IDs rejected',lambda:find('owner.wall.ground.6').__setitem__('ld_id','owner.wall.ground.5'))
refuse('missing source lighting links rejected',lambda:bpy.context.scene.__delitem__('ld_lighting'))
refuse('malformed source lighting links rejected',lambda:bpy.context.scene.__setitem__('ld_lighting','{'))
refuse('missing source SUN rejected',lambda:bpy.data.objects.remove(find('lighting.fill'),do_unlink=True))
refuse('wrong source lamp type rejected',lambda:setattr(find('lighting.key').data,'type','POINT'))
refuse('hidden source SUN rejected',lambda:setattr(find('lighting.key'),'hide_render',True))
refuse('hidden source Lighting collection rejected',lambda:setattr(bpy.context.scene.collection.children['Lighting'],'hide_viewport',True))
refuse('shadowed source SUN rejected',lambda:setattr(find('lighting.key').data,'use_shadow',True))
refuse('scaled source SUN rejected',lambda:setattr(find('lighting.key'),'scale',(1,2,1)))
refuse('wrong source colour management rejected',lambda:setattr(bpy.context.scene.view_settings,'gamma',1.2))
def extra_lamp():
 data=bpy.data.lights.new('extra','SUN');obj=bpy.data.objects.new('extra',data)
 obj['ld_id']='lighting.extra';obj['ld_kind']='light';bpy.context.scene.collection.objects.link(obj)
refuse('extra source lamp rejected',extra_lamp)
refuse('missing candle source links rejected',lambda:bpy.context.scene.__delitem__('ld_candle_pilot'))
refuse('malformed candle source links rejected',lambda:bpy.context.scene.__setitem__('ld_candle_pilot','{'))
refuse('missing candle room marker rejected',lambda:bpy.data.objects.remove(find('lighting.pilot.room'),do_unlink=True))
refuse('rotated candle room marker rejected',lambda:setattr(find('lighting.pilot.room'),'rotation_euler',(0,0,.1)))
refuse('candle outside room rejected',lambda:setattr(find('lighting.candle.0').location,'z',5))
refuse('wrong candle lamp type rejected',lambda:setattr(find('lighting.candle.0').data,'type','SUN'))
refuse('hidden candle source rejected',lambda:setattr(find('lighting.candle.0'),'hide_render',True))
refuse('unbounded candle radius rejected',lambda:setattr(find('lighting.candle.0').data,'use_custom_distance',False))
refuse('zero candle energy rejected',lambda:setattr(find('lighting.candle.0').data,'energy',0))
refuse('nonunit scale rejected',lambda:setattr(find('visual.environment.environment.wall-base.ground.6'),'scale',(1.2,1,1)))
refuse('nonrectangular mesh rejected',lambda:setattr(find('visual.environment.environment.wall-base.ground.6').data.vertices[0].co,'x',0.01))
refuse('rotated collision box rejected',lambda:setattr(find('marker.collision.wall.ground.6'),'rotation_euler',(0,0,0.1)))
refuse('wall vertical offset rejected',lambda:setattr(find('owner.wall.ground.6').location,'z',0.1))
refuse('non-Z stair rejected',lambda:setattr(find('marker.stair.0.end').location,'x',1.2))
refuse('nearly Z-aligned stair rejected',lambda:setattr(find('marker.stair.0.end').location,'x',find('marker.stair.0.end').location.x+0.000005))
def embedded():
 scene=bpy.context.scene;doc=json.loads(scene['ld_structure']);doc['layout']['siteBounds']=[-24,-12,10,14];scene['ld_structure']=json.dumps(doc)
refuse('embedded bootstrap geometry rejected',embedded)
def section_owner(mode):
 scene=bpy.context.scene;doc=json.loads(scene['ld_structure']);env=doc['presentation']['environment'];pieces=env['section']['pieces']
 if mode=='missing':pieces[:]=[p for p in pieces if p['node']!='environment.wall-top.ground.6']
 elif mode=='duplicate':pieces.append(dict(pieces[0]))
 else:
  group=env['stairs'][0]['node']
  child=next(o['ld_id'].removeprefix('visual.environment.') for o in scene.objects if o.get('ld_kind')=='visual' and o.parent and o.parent.get('ld_id')=='visual.environment.'+group)
  owner=dict(next(p for p in pieces if p['node']==group));owner['node']=child;pieces.append(owner)
 scene['ld_structure']=json.dumps(doc)
refuse('missing wall-top section owner rejected',lambda:section_owner('missing'))
refuse('duplicate section owner rejected',lambda:section_owner('duplicate'))
refuse('overlapping stair and child owners rejected',lambda:section_owner('overlap'))
def unsupported_material(socket,value):
 node=next(n for n in find('visual.environment.environment.wall-base.ground.6').data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
 node.inputs[socket].default_value=value
refuse('unexported transmission rejected',lambda:unsupported_material('Transmission Weight',1))
refuse('unexported coat rejected',lambda:unsupported_material('Coat Weight',1))
refuse('unexported emission rejected',lambda:unsupported_material('Emission Strength',1))
refuse('unexported IOR rejected',lambda:unsupported_material('IOR',2))
def rotate_opening():
 doc=json.loads(bpy.context.scene['ld_structure'])
 identity=next(p['node'] for p in doc['presentation']['environment']['section']['pieces'] if p['role']=='opening')
 obj=find('visual.environment.'+identity)
 obj.rotation_euler.z+=1.5707963267948966
refuse('rotated opening clipping owner rejected',rotate_opening)
def rotate_crossing():
 doc=json.loads(bpy.context.scene['ld_structure'])
 identity=doc['presentation']['stage']['bindings']['shortcutDoor']
 obj=find('visual.stage.'+identity)
 obj.rotation_euler.z+=1.5707963267948966
refuse('rotated crossing clipping owner rejected',rotate_crossing)
(folder/'proof.json').write_text(json.dumps({'passed':True,'checks':checks,'openArtistSceneTouched':False},indent=2)+'\\n')
'''.replace("ROOT_VALUE", repr(str(ROOT))).replace("FOLDER_VALUE", repr(str(folder))))
    with (folder / "blender.log").open("w") as out:
        result = subprocess.run(["/Applications/Blender.app/Contents/MacOS/Blender", "--background", "--factory-startup",
                                 "--python-exit-code", "1", "--python", str(script)], stdout=out, stderr=subprocess.STDOUT)
    require(sha(source) == before, "Headless tests changed the canonical authored source")
    require(result.returncode == 0, "Scratch Blender controls failed; inspect private " + str(folder / "blender.log"))
    proof = json.loads((folder / "proof.json").read_text())
    # Exercise the public command against disposable copies, not just its helpers.
    # A successful rejection must leave both names and the source bytes intact.
    hardlink, symlink = folder / "hardlink-output.json", folder / "symlink-output.json"
    hardlink.hardlink_to(scratch_source)
    symlink.symlink_to(scratch_source)
    for name, output, message in (("same-path", scratch_source, "must not alias"),
                                  ("hardlink", hardlink, "must not alias"),
                                  ("symlink", symlink, "must not be a symbolic link")):
        log = folder / (name + ".log")
        with log.open("w") as out:
            rejected = subprocess.run(["/Applications/Blender.app/Contents/MacOS/Blender", "--background", "--factory-startup",
                                       "--python-exit-code", "1", "--python", str(HERE / "export.py"), "--",
                                       "--source", str(scratch_source), "--output", str(output)], stdout=out, stderr=subprocess.STDOUT)
        require(rejected.returncode != 0 and message in log.read_text(), "Source alias was not safely refused: " + name)
        require(sha(scratch_source) == before and output.samefile(scratch_source), "Alias rejection damaged the scratch source: " + name)
        proof["checks"].append(name + " output rejected without changing source")
    exported = folder / "separate-output.json"
    with (folder / "separate-output.log").open("w") as out:
        accepted = subprocess.run(["/Applications/Blender.app/Contents/MacOS/Blender", "--background", "--factory-startup",
                                   "--python-exit-code", "1", "--python", str(HERE / "export.py"), "--",
                                   "--source", str(scratch_source), "--output", str(exported)], stdout=out, stderr=subprocess.STDOUT)
    require(accepted.returncode == 0 and exported.is_file() and sha(scratch_source) == before,
            "Separate scratch export failed or changed its source")
    proof["checks"].append("separate scratch output exported without changing source")
    (folder / "proof.json").write_text(json.dumps(proof, indent=2) + "\n")
    print(json.dumps({"passed": proof["passed"], "checks": len(proof["checks"]), "canonicalSourceUnchanged": True,
                      "scratch": str(folder)}, sort_keys=True))


if __name__ == "__main__":
    main()
