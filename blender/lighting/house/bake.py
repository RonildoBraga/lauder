"""Bake a small floor-owned actor tint field from the checked physical house rig."""
import argparse
import json
import math
from pathlib import Path
import shutil
import sys

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from source import ROOT, WORLD, FIELD, RECEIPT, prepare, fingerprints, digest
sys.path.insert(0,str(ROOT/'sprites/scripts'))
sys.path.insert(0,str(ROOT/'blender'))
from png import read
from contract import field_inputs, floor_colours_from_png, validate_render
from lighting.profile import resolve_recipe

C = Matrix(((-1,0,0,0),(0,0,1,0),(0,1,0,0),(0,0,0,1)))
TOOLS = ['blender/lighting/house/'+n for n in ('bake.py','contract.py','validate.py')]


def probe(scene, collection, folder, name, origin, cell, width, height, elevation):
    x,z = origin; left,bottom = x-cell/2,z-cell/2
    right,top = left+width*cell,bottom+height*cell
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(left,elevation,bottom),(left,elevation,top),
                      (right,elevation,top),(right,elevation,bottom)],[],[(0,1,2,3)])
    mesh.transform(C)
    uv = mesh.uv_layers.new(name='Tint probes')
    for loop,value in zip(uv.data,[(0,0),(0,1),(1,1),(1,0)]): loop.uv=value
    obj = bpy.data.objects.new(name,mesh);collection.objects.link(obj)
    obj['_sprite_tint_probe']=True
    obj.visible_shadow=False;obj.visible_diffuse=False
    obj.visible_glossy=False;obj.visible_transmission=False;obj.visible_volume_scatter=False
    if sum(bool(o.get('_sprite_tint_probe')) for o in collection.objects)!=1:
        raise ValueError('Probe cards must be baked sequentially, never together')
    mat=bpy.data.materials.new(name);mat.use_nodes=True
    nodes=mat.node_tree.nodes;nodes.clear()
    diffuse=nodes.new('ShaderNodeBsdfDiffuse');diffuse.inputs['Color'].default_value=(1,1,1,1)
    output=nodes.new('ShaderNodeOutputMaterial');mat.node_tree.links.new(diffuse.outputs[0],output.inputs['Surface'])
    image=bpy.data.images.new(name,width=width,height=height,alpha=True,float_buffer=True)
    image.colorspace_settings.name='Linear Rec.709'
    target=nodes.new('ShaderNodeTexImage');target.image=image;nodes.active=target
    mesh.materials.append(mat)
    bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);bpy.context.view_layer.objects.active=obj
    scene.render.bake.use_pass_direct=True;scene.render.bake.use_pass_indirect=True;scene.render.bake.use_pass_color=True
    scene.render.bake.margin=0;scene.render.bake.use_selected_to_active=False
    bpy.ops.object.bake(type='DIFFUSE')
    path=folder/(name+'.png');image.save_render(str(path),scene=scene)
    w,h,pixels=read(path)
    if [w,h] != [width,height]:raise ValueError('Probe bake dimensions changed')
    colours=floor_colours_from_png(width,height,pixels)
    bpy.data.objects.remove(obj,do_unlink=True)
    return colours


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,required=True);parser.add_argument('--publish',action='store_true')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    folder=args.output.resolve()
    if folder.exists() or not folder.is_relative_to(ROOT/'.local'):raise ValueError('Use a fresh ignored output folder')
    folder.mkdir(parents=True)
    before=field_inputs();tools={n:digest(ROOT/n) for n in TOOLS}
    world=json.loads((ROOT/WORLD).read_text())
    scene,collection,physical,record=prepare()
    recipe=resolve_recipe(json.loads((ROOT/'sprites/environment/house.json').read_text()),ROOT)
    scene.view_settings.exposure=recipe['render']['exposure']
    record.update(exposure=scene.view_settings.exposure, gamma=scene.view_settings.gamma,
                  viewTransform=scene.view_settings.view_transform, look=scene.view_settings.look,
                  displayDevice=scene.display_settings.display_device)
    validate_render(record,recipe['render'])
    lowx,lowz,highx,highz=world['layout']['buildingBounds'];cell=.5
    width,height=math.ceil((highx-lowx)/cell),math.ceil((highz-lowz)/cell)
    origin=[lowx+cell/2,lowz+cell/2]
    floors=[]
    for level in sorted(world['layout']['levels'],key=lambda value:value['id']):
        colours=probe(scene,collection,folder,'floor-'+str(level['id']),origin,cell,width,height,level['elevation']+1.05)
        valid=[]
        for row in range(height):
            for col in range(width):
                point=[origin[0]+col*cell,origin[1]+row*cell]
                contains=lambda r:r[0]<=point[0]<=r[2] and r[1]<=point[1]<=r[3]
                valid.append(any(contains(r) for r in level['floors']) and not any(contains(w['bounds']) for w in level['walls']))
        floors.append({'level':level['id'],'origin':origin,'cellSize':cell,'width':width,'height':height,
                       'colours':colours,'valid':valid})
    outside=probe(scene,collection,folder,'outside',[5,5],.5,1,1,1.05)[0]
    data={'version':1,'minimum':.22,'outsideColour':outside,'floors':floors}
    path=folder/'sprite-lighting.json';path.write_text(json.dumps(data,separators=(',',':'),sort_keys=True)+'\n')
    if field_inputs()!=before or tools!={n:digest(ROOT/n) for n in TOOLS}:raise ValueError('Source/producer changed during probe bake')
    record.update(inputs=before,tools=tools,outputs={FIELD:digest(path)},
                  coordinateConvention='runtime X/Z; row-major increasing Z then X; origin is first cell centre',
                  colourConvention='White diffuse chest-height probe, Cycles direct+indirect, AgX display RGB multipliers; approximate actor tint, not physical relighting',
                  sourceUnchanged=True,chestHeight=1.05,outsideProbe=[5,1.05,5])
    record['probeIsolation']={'onePlaneAtATime':True,'castsShadow':False,'diffuse':False,
                              'glossy':False,'transmission':False,'volumeScatter':False,
                              'normal':'runtime +Y'}
    receipt=folder/'manifest.json';receipt.write_text(json.dumps(record,separators=(',',':'),sort_keys=True)+'\n')
    from contract import verify
    proof=verify(directory=folder)
    if args.publish:
        shutil.copy2(path,ROOT/FIELD);shutil.copy2(receipt,ROOT/RECEIPT);verify()
    print(json.dumps(proof,sort_keys=True))


if __name__=='__main__':main()
