"""Bounded real capture controls for authored section colour and literal unlit cues."""
import argparse
import importlib.util
import json
from pathlib import Path
import sys

import bpy

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'sprites/scripts'))
sys.path.insert(0,str(ROOT/'blender/lighting/house'))
from source import prepare,fingerprints,capture_owners
from png import read

def module(name,path):
    spec=importlib.util.spec_from_file_location(name,path)
    value=importlib.util.module_from_spec(spec);spec.loader.exec_module(value)
    return value

export=module('appearance_export',ROOT/'sprites/scripts/house-export.py')
bake=module('appearance_bake',ROOT/'sprites/scripts/house-bake.py')
house=export.house
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--layout',type=Path,required=True)
parser.add_argument('--output',type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index('--')+1:])
folder=args.output.resolve()
assert bpy.app.background and folder.is_relative_to(ROOT/'.local') and not folder.exists()
folder.mkdir(parents=True)
binding=house.geometry_binding(args.layout,ROOT)
source=house.geometry(json.loads(args.layout.read_text()))
before=fingerprints()
tools={str(p.relative_to(ROOT)):house.sha(p) for p in (Path(__file__),ROOT/'sprites/scripts/house-bake.py',
                                                     ROOT/'sprites/scripts/house-validate.py')}
scene,collection,physical,_=prepare()
world=json.loads((ROOT/'apple/sources/content/house-level.json').read_text())
recipe=house.resolve_recipe(json.loads((ROOT/house.RECIPE).read_text()),ROOT)
owners=capture_owners(scene,physical,source['boxes'])
section=house.section_appearance(world,source['boxes'])
assert len(section['wallBaseUpFaces'])==17 and len(section['doorwayJambs'])==8, section
frames=export.plan(source,recipe)
by_owner={f['placement']['id']:f for f in frames}
# These are deliberately named regression samples, not production policy exceptions.
base='environment.wall-base.ground.5'
jamb='dungeon.doorway.hall.part0'
cue='dungeon.doorway.hall.part1'
floor='environment.floor.cellar.surface0'
cap=next(i for i,v in owners.items() if v['kind']=='generated-section-cap')
assert base in section['wallBaseUpFaces'] and jamb in section['doorwayJambs']
chosen=[by_owner[i] for i in (base,jamb,cue,floor,cap)]
disabled={**section,'wallBaseUpFaces':[],'doorwayJambs':[]}
records={}
for name,policy in [('physical-only',disabled),('authored-sections',section)]:
    target=folder/name;target.mkdir()
    pipeline=bake.colour_pipeline
    if name=='physical-only':
        # Actual old policy control: unlit emission also used the lit AgX/denoising settings.
        bake.colour_pipeline=lambda scene,render,unlit=False:pipeline(scene,render,unlit=False)
    try:records[name]=bake.capture_frames(scene,collection,physical,chosen,recipe,owners,policy,target)
    finally:bake.colour_pipeline=pipeline

images={name:{owner:read(folder/name/(by_owner[owner]['id']+'.png'))
             for owner in (base,jamb,cue,floor,cap)} for name in records}
before_images,after_images=images['physical-only'],images['authored-sections']
for identity in before_images:
    a,b=before_images[identity],after_images[identity]
    assert a[:2]==b[:2] and a[2][3::4]==b[2][3::4], ('changed geometry/alpha',identity)
    assert by_owner[identity]['canvas']==export.plan({'boxes':[by_owner[identity]['placement']]},recipe)[0]['canvas']
assert before_images[floor]==after_images[floor], 'Section material changed the lit floor capture'

def pixels(image):
    return [i for i in range(0,len(image[2]),4) if image[2][i+3]>250]

def means(image,mask):
    return [sum(image[2][i+c] for i in mask)/len(mask) for c in range(3)]

def top_region(frame,width,height):
    box=frame['box'];points=[]
    for x,z in [(-.5,-.5),(-.5,.5),(.5,.5),(.5,-.5)]:
        point=house.rotate(box['rotation'],[x*box['size'][0],.5*box['size'][1],z*box['size'][2]])
        u,v=house.project(point,recipe);points.append((u+frame['canvas']['pivot'][0],frame['canvas']['pivot'][1]-v))
    result=set()
    for y in range(height):
        for x in range(width):
            distances=[]
            for a,b in zip(points,points[1:]+points[:1]):
                dx,dy=b[0]-a[0],b[1]-a[1]
                distances.append((dx*(y+.5-a[1])-dy*(x+.5-a[0]))/(dx*dx+dy*dy)**.5)
            if min(distances)>.75 or max(distances)<-.75:result.add((y*width+x)*4)
    return result

base_before,base_after=before_images[base],after_images[base]
top=top_region(by_owner[base],*base_before[:2])&set(pixels(base_after))
assert top, 'Regression did not inspect a real upper face'
base_means={name:means(image,top) for name,image in [('before',base_before),('after',base_after)]}
assert min(base_means['after'])>15 and base_means['after'][0]>base_means['before'][0]+15, base_means
jamb_mask=pixels(after_images[jamb]);jamb_means={
    name:means(image,jamb_mask) for name,image in [('before',before_images[jamb]),('after',after_images[jamb])]}
assert min(jamb_means['after'])>15 and jamb_means['after'][0]>jamb_means['before'][0]+15,jamb_means

# Strong side-face pixels must keep their physical candle/sunset shading.
w,h=base_after[:2];top_all=top_region(by_owner[base],w,h)
side=[]
for i in pixels(base_after):
    x,y=(i//4)%w,(i//4)//w
    if not (3<=x<w-3 and 3<=y<h-3):continue
    neighbors=[((y+dy)*w+x+dx)*4 for dx in range(-3,4) for dy in range(-3,4)]
    if all(base_after[2][j+3]>250 for j in neighbors) and not any(j in top_all for j in neighbors):side.append(i)
assert side, 'Regression did not inspect any side-face interior'
side_error=sum(abs(base_before[2][i+c]-base_after[2][i+c]) for i in side for c in range(3))/(3*len(side))
assert side_error<1, ('Side-wall lighting changed',side_error)

for identity in (cue,cap):
    image=after_images[identity];opaque=pixels(image)
    expected=[round(v*255) for v in by_owner[identity]['box']['colour']]
    matching=[i for i in opaque if all(abs(image[2][i+c]-expected[c])<=1 for c in range(3))]
    assert matching and len(matching)/len(opaque)>.8, ('Unlit colour does not match declared sRGB',identity,expected)

lights=[o for o in collection.objects if o.type=='LIGHT'];states=[o.hide_render for o in lights]
for light in lights:light.hide_render=True
unlit_folder=folder/'no-lights';unlit_folder.mkdir()
bake.capture_frames(scene,collection,physical,[by_owner[cap]],recipe,owners,section,unlit_folder)
for light,state in zip(lights,states):light.hide_render=state
assert read(unlit_folder/(by_owner[cap]['id']+'.png'))==after_images[cap], 'Cap changed with all lights off'
assert fingerprints()==before
assert tools=={name:house.sha(ROOT/name) for name in tools}
proof={'passed':True,'sourceFilesUnchanged':True,'geometryInputSHA256':house.sha(args.layout),
       'geometryCodeProvenance':binding,'inputs':before,'tools':tools,
       'sectionAppearance':section,'sampleOwners':[base,jamb,cue,floor,cap],
       'baseTopMeanRGB':base_means,'jambMeanRGB':jamb_means,'sideFaceMeanRGBError':side_error,
       'geometryAlphaCanvasAndPivotUnchanged':True,'litFloorRGBAUnchanged':True,
       'unlitCapLightsOnOffRGBAEqual':True,'captureRecords':records,
       'declaredUnlitRGB':{i:[round(v*255) for v in by_owner[i]['box']['colour']] for i in (cue,cap)}}
(folder/'proof.json').write_text(json.dumps(proof,indent=2,sort_keys=True)+'\n')
print(json.dumps(proof,sort_keys=True))
