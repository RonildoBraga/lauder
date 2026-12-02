"""Headless isolated fixed-camera house-part capture; never accesses the artist session."""
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix,Quaternion,Vector
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "blender"))
from lighting.profile import actual_lights, linear

assert bpy.app.background, 'Use a separate headless process'
job_path=Path(sys.argv[sys.argv.index('--')+1]);job=json.loads(job_path.read_text())
recipe=job['recipe'];render=recipe['render'];scene=bpy.context.scene
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
C=Matrix(((-1,0,0,0),(0,0,1,0),(0,1,0,0),(0,0,0,1)))
pitch,yaw=[math.radians(recipe['camera'][k]) for k in ('pitchDegrees','yawDegrees')]
back=Vector((math.sin(yaw)*math.cos(pitch),math.sin(pitch),math.cos(yaw)*math.cos(pitch)))
right=Vector((math.cos(yaw),0,-math.sin(yaw)));up=back.cross(right)
bpy.ops.object.camera_add();camera=bpy.context.object
camera.data.type='ORTHO';camera.data.sensor_fit='VERTICAL';camera.data.dof.use_dof=False
camera.data.clip_start=.01;camera.data.clip_end=200;scene.camera=camera
lights={}
for name in ('key','fill'):
    value=render[name];bpy.ops.object.light_add(type='SUN');light=bpy.context.object
    position=C@Vector(value['position']);light.rotation_euler=(-position).to_track_quat('-Z','Y').to_euler()
    light.data.energy=value['energy'];light.data.color=[linear(v) for v in value['colour']]
    light.data.use_shadow=False;lights[name]=light
world=bpy.data.worlds.new('Fixed house-sprite world');world.use_nodes=True
world.node_tree.nodes['Background'].inputs['Strength'].default_value=0;scene.world=world
scene.render.engine=render['engine'];scene.eevee.taa_render_samples=render['samples']
if hasattr(scene.eevee,'use_raytracing'):scene.eevee.use_raytracing=False
scene.render.film_transparent=True;scene.render.use_compositing=False;scene.render.use_sequencer=False
scene.render.dither_intensity=0;scene.render.use_motion_blur=False
scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA'
scene.render.image_settings.color_depth='8';scene.render.resolution_percentage=100
scene.render.pixel_aspect_x=scene.render.pixel_aspect_y=1
scene.display_settings.display_device=render['displayDevice'];scene.view_settings.view_transform=render['viewTransform']
scene.view_settings.look=render['look'];scene.view_settings.exposure=render['exposure']
scene.view_settings.gamma=render['gamma'];scene.render.threads_mode='FIXED';scene.render.threads=2
bpy.ops.mesh.primitive_cube_add(size=1);object=bpy.context.object;object.name='Isolated captured house part'
material=bpy.data.materials.new('House part colour');material.use_nodes=True
nodes=material.node_tree.nodes;links=material.node_tree.links
bsdf=nodes.get('Principled BSDF');bsdf.inputs['Roughness'].default_value=1
object.data.materials.append(material)
source=job_path.parent/'house-sprites.blend';bpy.ops.wm.save_as_mainfile(filepath=str(source),check_existing=False)
before=hashlib.sha256(source.read_bytes()).hexdigest();maximum_error=0
linear=lambda v:v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
for frame in job['frames']:
    box=frame['box'];canvas=frame['canvas'];width,height=canvas['size'];ppm=recipe['pixelsPerMetre']
    q=box['rotation'];object.matrix_world=C@Matrix.LocRotScale(Vector((0,0,0)),Quaternion((q[3],*q[:3])),Vector(box['size']))
    colour=tuple(linear(v) for v in box['colour'])+(1,)
    bsdf.inputs['Base Color'].default_value=(0,0,0,1) if frame['unlit'] else colour
    bsdf.inputs['Emission Color'].default_value=colour if frame['unlit'] else (0,0,0,1)
    bsdf.inputs['Emission Strength'].default_value=1 if frame['unlit'] else 0
    left,top=canvas['projectedOrigin'];centre=right*((left+width/2)/ppm)+up*((top-height/2)/ppm)
    matrix=Matrix((right,up,back)).transposed().to_4x4();matrix.translation=centre+back*40
    camera.matrix_world=C@matrix;camera.data.ortho_scale=height/ppm
    scene.render.resolution_x=width;scene.render.resolution_y=height
    bpy.context.view_layer.update()
    for vertex in object.data.vertices:
        point=object.matrix_world@vertex.co
        actual=world_to_camera_view(scene,camera,point)
        runtime=C@point
        expected=(right.dot(runtime)*ppm-left,top-up.dot(runtime)*ppm)
        error=max(abs(actual.x*width-expected[0]),abs((1-actual.y)*height-expected[1]))
        maximum_error=max(maximum_error,error)
    if maximum_error>.02:raise ValueError('Fixed-camera projection differs from depth mesh')
    scene.render.filepath=str(job_path.parent/(frame['id']+'.png'));bpy.ops.render.render(write_still=True)
assert hashlib.sha256(source.read_bytes()).hexdigest()==before,'Derived source changed during capture'
record={'mode':'isolated-fixed-camera-box-sprites','frames':len(job['frames']),
        'maximumProjectionErrorPixels':maximum_error,'shadows':False,'ambientOcclusion':False,
        'blenderVersion':bpy.app.version_string,'exposure':scene.view_settings.exposure,
        'sourceBefore':before,'sourceAfter':hashlib.sha256(source.read_bytes()).hexdigest()}
record['lights']=actual_lights(lights,C)
(job_path.parent/'render-record.json').write_text(json.dumps(record,sort_keys=True)+'\n')
