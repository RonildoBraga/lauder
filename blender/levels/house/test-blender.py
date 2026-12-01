#!/usr/bin/env python3
"""Independent saved-object edit/export controls, using a separate headless scratch process."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
from level import SOURCE, require, sha


def main():
    source = ROOT / SOURCE
    before = sha(source)
    folder = Path(tempfile.mkdtemp(prefix="world-source-test-", dir=ROOT / ".local"))
    script = folder / "probe.py"
    script.write_text('''import bpy,json,sys
from pathlib import Path
root=Path(ROOT_VALUE)
folder=Path(FOLDER_VALUE)
sys.path.insert(0,str(root/'blender/levels/house'))
sys.path.insert(0,str(root/'blender/scripts'))
from export import read_scene
from level import canonical
from privacy import forget_local_paths
source=root/'blender/levels/house/house.blend'
def load():bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False)
def find(identity):return next(o for o in bpy.context.scene.objects if o.get('ld_id')==identity)
load()
baseline=read_scene()
wall=find('owner.wall.ground.6')
wall.location.x-=0.125
base=find('visual.environment.environment.wall-base.ground.6')
shader=next(n for n in base.data.materials[0].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
shader.inputs['Base Color'].default_value[0]=0.25
bpy.context.view_layer.update()
edited=folder/'edited-wall.blend'
forget_local_paths(edited)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(edited),check_existing=False,compress=True)
bpy.ops.wm.open_mainfile(filepath=str(edited),load_ui=False)
actual=read_scene()
before=next(l for l in baseline['layout']['levels'] if l['id']==0)['walls'][6]['bounds']
after=next(l for l in actual['layout']['levels'] if l['id']==0)['walls'][6]['bounds']
assert all(abs((b-a)-(0.125 if i in (0,2) else 0))<0.00001 for i,(a,b) in enumerate(zip(before,after)))
for name in ('environment.wall-base.ground.6','environment.wall-top.ground.6'):
 a=next(n for n in baseline['presentation']['environment']['nodes'] if n['id']==name)
 b=next(n for n in actual['presentation']['environment']['nodes'] if n['id']==name)
 assert a['parent']==b['parent'] and abs(b['position'][0]-a['position'][0]-0.125)<0.00001
colour=next(n for n in actual['presentation']['environment']['nodes'] if n['id']=='environment.wall-base.ground.6')['box']['colour'][0]
assert abs(colour-0.53709873)<0.00001
(folder/'edited-level.json').write_bytes(canonical(actual))
checks=['saved wall-owner move changes collision and both visual pieces','shader edit changes exported material RGB']
def refuse(label,mutation):
 load();mutation();bpy.context.view_layer.update()
 try:read_scene()
 except ValueError:checks.append(label);return
 raise AssertionError('invalid saved-object state accepted: '+label)
refuse('duplicate stable IDs rejected',lambda:find('owner.wall.ground.6').__setitem__('ld_id','owner.wall.ground.5'))
refuse('nonunit scale rejected',lambda:setattr(find('visual.environment.environment.wall-base.ground.6'),'scale',(1.2,1,1)))
refuse('nonrectangular mesh rejected',lambda:setattr(find('visual.environment.environment.wall-base.ground.6').data.vertices[0].co,'x',0.01))
refuse('rotated collision box rejected',lambda:setattr(find('marker.collision.wall.ground.6'),'rotation_euler',(0,0,0.1)))
refuse('wall vertical offset rejected',lambda:setattr(find('owner.wall.ground.6').location,'z',0.1))
refuse('non-Z stair rejected',lambda:setattr(find('marker.stair.0.end').location,'x',1.2))
def embedded():
 scene=bpy.context.scene;doc=json.loads(scene['ld_structure']);doc['layout']['siteBounds']=[-24,-12,10,14];scene['ld_structure']=json.dumps(doc)
refuse('embedded bootstrap geometry rejected',embedded)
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
    print(json.dumps({"passed": proof["passed"], "checks": len(proof["checks"]), "canonicalSourceUnchanged": True,
                      "scratch": str(folder)}, sort_keys=True))


if __name__ == "__main__":
    main()
