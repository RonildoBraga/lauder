"""Read-only saved-owner parity and actual coplanar-shadow regression in scratch Blender."""
import argparse
import copy
import importlib.util
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(ROOT/'sprites/scripts'))
from source import prepare, fingerprints, capture_owners, coincident_meshes
from png import read
spec = importlib.util.spec_from_file_location('house_export', ROOT/'sprites/scripts/house-export.py')
export = importlib.util.module_from_spec(spec); spec.loader.exec_module(export)
spec = importlib.util.spec_from_file_location('house_bake', ROOT/'sprites/scripts/house-bake.py')
bake = importlib.util.module_from_spec(spec); spec.loader.exec_module(bake)

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
folder = args.output.resolve()
assert folder.is_relative_to(ROOT/'.local') and not folder.exists(), 'Use a fresh ignored output'
folder.mkdir(parents=True)
before = fingerprints()
scene, collection, physical, _ = prepare()
recipe = export.house.resolve_recipe(json.loads((ROOT/export.house.RECIPE).read_text()), ROOT)
scene.view_settings.exposure = recipe['render']['exposure']
placements = json.loads((ROOT/'sprites/atlas/environment/house/house-sprites.json').read_text())['instances']
owners = capture_owners(scene, physical, placements)
assert len(owners) == len(placements)
assert 'environment.void' not in physical
assert all(obj.get('ld_domain') == 'environment' for obj in physical.values())
counts = {kind: sum(v['kind'] == kind for v in owners.values()) for kind in {v['kind'] for v in owners.values()}}
assert counts['generated-section-cap']==1 and counts['physical-environment']>20
assert counts['stage-presentation']>0 and counts['presentation-helper']>0
invalid = copy.deepcopy(placements); invalid[0]['id'] = 'unknown'
try: capture_owners(scene, physical, invalid)
except ValueError: pass
else: raise AssertionError('An unmapped capture must fail')

C = Matrix(((-1,0,0,0),(0,0,1,0),(0,1,0,0),(0,0,0,1)))
bpy.ops.mesh.primitive_cube_add(size=1)
target = bpy.context.object
for parent in list(target.users_collection): parent.objects.unlink(target)
collection.objects.link(target)
for placement in placements:
    q = placement['rotation']
    target.matrix_world = C @ Matrix.LocRotScale(Vector(placement['position']),
                            Quaternion((q[3],*q[:3])), Vector(placement['size']))
    owner = owners[placement['id']]
    source = physical.get(owner['physicalID'])
    if source:
        assert coincident_meshes(target, {owner['physicalID']:source}) == [owner['physicalID']], placement['id']
        source.hide_render = True
    assert not coincident_meshes(target, physical), placement['id']
    if source: source.hide_render = False

# Compare the complete current ground slab to its saved structural source owner.
placement = next(p for p in placements if p['id'] == 'environment.ground.0.inside')
owner = owners[placement['id']]
assert owner['physicalID'] == 'environment.ground.0.inside'
source = physical[owner['physicalID']]
frame = export.plan({'boxes':[placement]}, recipe)[0]
q = placement['rotation']; position = Vector(placement['position'])
target.matrix_world = C @ Matrix.LocRotScale(position, Quaternion((q[3],*q[:3])), Vector(placement['size']))
target.data.materials.clear(); target.data.materials.append(source.data.materials[0])
pitch,yaw = (math.radians(recipe['camera'][key]) for key in ('pitchDegrees','yawDegrees'))
back = Vector((math.sin(yaw)*math.cos(pitch),math.sin(pitch),math.cos(yaw)*math.cos(pitch)))
right = Vector((math.cos(yaw),0,-math.sin(yaw))); up = back.cross(right)
width,height = frame['canvas']['size']; left,top = frame['canvas']['projectedOrigin']; ppm = recipe['pixelsPerMetre']
centre = position+right*((left+width/2)/ppm)+up*((top-height/2)/ppm)
data = bpy.data.cameras.new('Regression camera'); camera = bpy.data.objects.new('Regression camera',data)
collection.objects.link(camera); scene.camera = camera
camera.data.type='ORTHO';camera.data.sensor_fit='VERTICAL';camera.data.ortho_scale=height/ppm
matrix=Matrix((right,up,back)).transposed().to_4x4();matrix.translation=centre+back*40;camera.matrix_world=C@matrix
scene.render.resolution_x,scene.render.resolution_y=width,height
images={}
for name in ('duplicate-shadow-owner','correct-replacement','saved-source-reference'):
    target.hide_render = name == 'saved-source-reference'
    source.hide_render = name == 'correct-replacement'
    source.visible_camera = name == 'saved-source-reference'
    scene.render.filepath = str(folder/(name+'.png'));bpy.ops.render.render(write_still=True)
    images[name] = read(folder/(name+'.png'))[2]
source.visible_camera=False;source.hide_render=False
mask=[i for i in range(0,width*height*4,4) if all(p[i+3]>250 for p in images.values())]
means={name:sum(p[i] for i in mask)/len(mask) for name,p in images.items()}
error=sum(abs(images['correct-replacement'][i+c]-images['saved-source-reference'][i+c])
          for i in mask for c in range(3))/(len(mask)*3)
# A whole ground-floor receiver has a different brightness distribution from the retired
# cellar. Use the same absolute source-parity tolerance for both positive and negative.
duplicate_error=sum(abs(images['duplicate-shadow-owner'][i+c]-images['saved-source-reference'][i+c])
                    for i in mask for c in range(3))/(len(mask)*3)
assert duplicate_error > 1.5, duplicate_error
assert error < 1.5, error
# The exterior sealing cap must reveal no candle/shadow pattern, even in the lit house.
cap = next(p for p in placements if owners[p['id']]['kind'] == 'generated-section-cap')
frame = export.plan({'boxes':[cap]}, recipe)[0]; position = Vector(cap['position'])
q = cap['rotation']; target.matrix_world = C @ Matrix.LocRotScale(position,Quaternion((q[3],*q[:3])),Vector(cap['size']))
material, colour_input = bake.capture_material(unlit=True)
linear = lambda v: v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4
colour_input.default_value = tuple(linear(v) for v in cap['colour'])+(1,)
target.data.materials.clear();target.data.materials.append(material);target.hide_render=False
width,height=frame['canvas']['size'];left,top=frame['canvas']['projectedOrigin']
centre=position+right*((left+width/2)/ppm)+up*((top-height/2)/ppm)
matrix=Matrix((right,up,back)).transposed().to_4x4();matrix.translation=centre+back*40;camera.matrix_world=C@matrix
camera.data.ortho_scale=height/ppm;scene.render.resolution_x,scene.render.resolution_y=width,height
lights=[obj for obj in collection.objects if obj.type=='LIGHT'];states=[obj.hide_render for obj in lights]
cap_images=[]
for name in ('unlit-lit','unlit-no-lights'):
    if name=='unlit-no-lights':
        for light in lights:light.hide_render=True
    scene.render.filepath=str(folder/(name+'.png'));bpy.ops.render.render(write_still=True)
    cap_images.append(read(folder/(name+'.png')))
for light,state in zip(lights,states):light.hide_render=state
assert cap_images[0] == cap_images[1], 'Unlit capture changed when physical lighting was disabled'
# Ignore the two-pixel antialias/denoiser silhouette band when checking uniform interior colour.
pixels=cap_images[0][2]
colours={tuple(pixels[(y*width+x)*4:(y*width+x)*4+3])
         for y in range(2,height-2) for x in range(2,width-2)
         if all(pixels[((y+dy)*width+x+dx)*4+3]==255
                for dx,dy in ((-2,-2),(-2,2),(2,-2),(2,2)))}
assert len(colours)==1, 'The sealing cap retained an interior lighting/shadow pattern'
assert fingerprints() == before
proof={'capturesMapped':len(owners),'ownerKinds':counts,'physicalGeometryParity':True,
       'coplanarShadowOwnersRejected':True,'redMean':means,'sourceReferenceMeanRGBError':error,'duplicateReferenceMeanRGBError':duplicate_error,
       'sourceFilesUnchanged':True,'unlitLitNoLightsRGBAEqual':True,
       'unlitOpaqueRGBColours':sorted(colours)}
(folder/'proof.json').write_text(json.dumps(proof,indent=2,sort_keys=True)+'\n')
print(json.dumps(proof,sort_keys=True))
