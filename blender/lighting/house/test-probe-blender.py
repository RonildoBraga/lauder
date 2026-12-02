"""Headless physical corner controls for the production UV-bake-to-world-row conversion."""
import argparse
import importlib.util
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
spec=importlib.util.spec_from_file_location('house_probe_bake',HERE/'bake.py')
bake=importlib.util.module_from_spec(spec);spec.loader.exec_module(bake)
assert bpy.app.background, 'Use a separate headless Blender process'
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--output',type=Path,required=True)
folder=parser.parse_args(sys.argv[sys.argv.index('--')+1:]).output.resolve()
assert folder.is_relative_to(bake.ROOT/'.local') and not folder.exists(), 'Use a fresh ignored output'
folder.mkdir(parents=True)
before=bake.fingerprints()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene;collection=scene.collection
scene.world=bpy.data.worlds.new('Black orientation-control world');scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=0
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=64;scene.cycles.seed=0
scene.cycles.use_adaptive_sampling=False;scene.cycles.use_denoising=True
scene.cycles.diffuse_bounces=4;scene.cycles.max_bounces=8
scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA'
scene.render.image_settings.color_depth='8';scene.render.dither_intensity=0
scene.display_settings.display_device='sRGB';scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.63
light_data=bpy.data.lights.new('Corner control','POINT');light_data.energy=80;light_data.shadow_soft_size=.05
light=bpy.data.objects.new('Corner control',light_data);collection.objects.link(light)
proof=[]
for name,position,expected in [('low-x-low-z',[-1,1,-1],0),('high-x-high-z',[1,1,1],8)]:
    light.location=bake.C@Vector(position)
    colours=bake.probe(scene,collection,folder,name,[-1,-1],1,3,3,0)
    brightness=[sum(colour) for colour in colours]
    peak=max(range(9),key=brightness.__getitem__)
    assert peak==expected,(name,peak,colours)
    opposite_z=(2-expected//3)*3+expected%3
    assert brightness[peak]>brightness[opposite_z]*1.3,(name,brightness)
    raw=bake.read(folder/(name+'.png'))[2]
    raw_brightness=[sum(raw[i:i+3]) for i in range(0,len(raw),4)]
    raw_peak=max(range(9),key=raw_brightness.__getitem__)
    assert raw_peak==opposite_z, 'PNG top-first rows must require the world-Z reversal'
    proof.append({'lightRuntimePosition':position,'expectedPeakCell':expected,'actualPeakCell':peak,'rawPNGTopFirstPeakCell':raw_peak,
                  'worldRowsLowToHighZ':colours,'brightnessAtMirroredZ':brightness[opposite_z]})
assert before==bake.fingerprints()
record={'productionProbeUsed':True,'worldOrigin':[-1,-1],'cellSize':1,'width':3,'height':3,
        'rows':'increasing runtime Z; within each row increasing runtime X',
        'pointLightCornerControls':proof,'sourceFilesUnchanged':True}
(folder/'proof.json').write_text(json.dumps(record,sort_keys=True,indent=2)+'\n')
print(json.dumps(record,sort_keys=True))
