"""Capture each runtime-resolved part in place, with the complete physical house lighting it."""
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'blender/lighting/house'))
from source import prepare, fingerprints, capture_owners, coincident_meshes

assert bpy.app.background, 'Use a separate headless process'
job_path = Path(sys.argv[sys.argv.index('--')+1]); job = json.loads(job_path.read_text())
recipe, render = job['recipe'], job['recipe']['render']
before = fingerprints(ROOT)
scene, collection, physical, record = prepare(ROOT)
scene.view_settings.exposure = render['exposure']
owners = capture_owners(scene, physical, [frame['placement'] for frame in job['frames']], ROOT)
control = job.get('control', 'lit')
if control not in ('lit', 'no-sun', 'no-candles'):
    raise ValueError('Unknown physical lighting control')
for obj in collection.objects:
    if obj.type == 'LIGHT':
        if control == 'no-sun' and obj.data.type == 'SUN': obj.hide_render = True
        if control == 'no-candles' and obj.data.type == 'SPOT': obj.hide_render = True
C = Matrix(((-1,0,0,0),(0,0,1,0),(0,1,0,0),(0,0,0,1)))
pitch, yaw = [math.radians(recipe['camera'][k]) for k in ('pitchDegrees','yawDegrees')]
back = Vector((math.sin(yaw)*math.cos(pitch), math.sin(pitch), math.cos(yaw)*math.cos(pitch)))
right = Vector((math.cos(yaw),0,-math.sin(yaw))); up = back.cross(right)
data = bpy.data.cameras.new('Capture camera'); camera = bpy.data.objects.new('Capture camera',data)
collection.objects.link(camera); scene.camera = camera
camera.data.type = 'ORTHO'; camera.data.sensor_fit = 'VERTICAL'; camera.data.dof.use_dof = False
camera.data.clip_start = .01; camera.data.clip_end = 200
bpy.ops.mesh.primitive_cube_add(size=1)
obj = bpy.context.object; obj.name = 'Disposable captured part'
for current in list(obj.users_collection): current.objects.unlink(obj)
collection.objects.link(obj)
material = bpy.data.materials.new('Captured appearance'); material.use_nodes = True
obj.data.materials.append(material)
bsdf = material.node_tree.nodes.get('Principled BSDF'); bsdf.inputs['Roughness'].default_value = 1
linear = lambda v: v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4
maximum_error = 0
for frame in job['frames']:
    box, canvas, placement = frame['box'], frame['canvas'], frame['placement']
    width,height = canvas['size']; ppm = recipe['pixelsPerMetre']; q = box['rotation']
    position = Vector(placement['position'])
    obj.matrix_world = C @ Matrix.LocRotScale(position,Quaternion((q[3],*q[:3])),Vector(box['size']))
    colour = tuple(linear(v) for v in box['colour'])+(1,)
    bsdf.inputs['Base Color'].default_value = (0,0,0,1) if frame['unlit'] else colour
    bsdf.inputs['Emission Color'].default_value = colour if frame['unlit'] else (0,0,0,1)
    bsdf.inputs['Emission Strength'].default_value = 1 if frame['unlit'] else 0
    left,top = canvas['projectedOrigin']
    centre = position+right*((left+width/2)/ppm)+up*((top-height/2)/ppm)
    matrix = Matrix((right,up,back)).transposed().to_4x4(); matrix.translation = centre+back*40
    camera.matrix_world = C@matrix; camera.data.ortho_scale = height/ppm
    scene.render.resolution_x,scene.render.resolution_y = width,height
    owner = owners[placement['id']]
    replaced = physical.get(owner['physicalID'])
    if replaced:
        if coincident_meshes(obj, {owner['physicalID']: replaced}) != [owner['physicalID']]:
            raise ValueError('Capture geometry differs from its declared physical source owner')
        replaced.hide_render = True
    if coincident_meshes(obj, physical):
        raise ValueError('Captured surface still has a coplanar physical shadow owner')
    bpy.context.view_layer.update()
    for vertex in obj.data.vertices:
        point = obj.matrix_world@vertex.co; actual = world_to_camera_view(scene,camera,point)
        local = C@point-position
        expected = (right.dot(local)*ppm-left,top-up.dot(local)*ppm)
        maximum_error = max(maximum_error,abs(actual.x*width-expected[0]),abs((1-actual.y)*height-expected[1]))
    if maximum_error > .02: raise ValueError('Fixed-camera projection differs from depth mesh')
    scene.render.filepath = str(job_path.parent/(frame['id']+'.png'))
    bpy.ops.render.render(write_still=True)
    if replaced: replaced.hide_render = False
if fingerprints(ROOT) != before: raise ValueError('Authored source changed during capture')
record.update(mode='placed-physical-house-sprites', frames=len(job['frames']),
              maximumProjectionErrorPixels=maximum_error, exposure=scene.view_settings.exposure,
              captureOwners=owners, coplanarShadowOwnersRejected=True,
              cameraHiddenPhysicalOccluders=True, shadows=True, control=control,
              sourceUnchanged=True, inputs=before, blenderVersion=bpy.app.version_string)
(job_path.parent/'render-record.json').write_text(json.dumps(record,sort_keys=True)+'\n')
