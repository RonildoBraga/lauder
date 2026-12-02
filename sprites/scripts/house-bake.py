"""Capture each runtime-resolved part in place, with the complete physical house lighting it."""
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
sys.path.insert(0, str(ROOT/'sprites/scripts'))
import importlib.util
spec=importlib.util.spec_from_file_location('house_appearance',ROOT/'sprites/scripts/house-validate.py')
appearance=importlib.util.module_from_spec(spec);spec.loader.exec_module(appearance)

def capture_material(unlit=False):
    """Black Principled still reflects light; unlit captures need an emission-only surface."""
    material = bpy.data.materials.new('Captured unlit appearance' if unlit else 'Captured appearance')
    material.use_nodes = True
    nodes = material.node_tree.nodes
    if unlit:
        nodes.clear()
        surface = nodes.new('ShaderNodeEmission')
        output = nodes.new('ShaderNodeOutputMaterial')
        material.node_tree.links.new(surface.outputs[0], output.inputs['Surface'])
        return material, surface.inputs['Color']
    surface = nodes.get('Principled BSDF'); surface.inputs['Roughness'].default_value = 1
    surface.inputs['Emission Color'].default_value = (0,0,0,1)
    surface.inputs['Emission Strength'].default_value = 0
    return material, surface.inputs['Base Color']


def section_material():
    """Camera-only architectural section colour; other rays keep the original physical BSDF."""
    material, base = capture_material()
    material.name = 'Camera-only authored section colour'
    nodes = material.node_tree.nodes
    emission = nodes.new('ShaderNodeEmission')
    path = nodes.new('ShaderNodeLightPath')
    mix = nodes.new('ShaderNodeMixShader')
    links = material.node_tree.links
    links.new(path.outputs['Is Camera Ray'],mix.inputs[0])
    links.new(nodes.get('Principled BSDF').outputs[0],mix.inputs[1])
    links.new(emission.outputs[0],mix.inputs[2])
    links.new(mix.outputs[0],nodes.get('Material Output').inputs['Surface'])
    return material,(base,emission.inputs['Color'])


def colour_pipeline(scene,render,unlit=False):
    scene.display_settings.display_device = render['displayDevice']
    scene.view_settings.view_transform = 'Standard' if unlit else render['viewTransform']
    scene.view_settings.look = 'None' if unlit else render['look']
    scene.view_settings.exposure = 0 if unlit else render['exposure']
    scene.view_settings.gamma = render['gamma']
    # A denoiser blurs tiny constant-colour emission cues; there is no lighting noise to remove.
    scene.cycles.use_denoising = not unlit
    return {'viewTransform':scene.view_settings.view_transform,'look':scene.view_settings.look,
            'exposure':scene.view_settings.exposure,'gamma':scene.view_settings.gamma,
            'displayDevice':scene.display_settings.display_device,'denoising':scene.cycles.use_denoising}


def capture_frames(scene,collection,physical,frames,recipe,owners,section,folder):
    """The production renderer, also used by bounded headless appearance controls."""
    render = recipe['render']
    pipelines = {'lit':colour_pipeline(scene,render),'unlit':colour_pipeline(scene,render,unlit=True)}
    physical_state = {key:(o.hide_render,o.visible_shadow,o.visible_diffuse)
                      for key,o in physical.items()}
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
    lit_material, lit_colour = capture_material()
    unlit_material, unlit_colour = capture_material(unlit=True)
    section_surface, section_colours = section_material()
    linear = lambda v: v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4
    maximum_error = 0
    frame_pipelines = {}
    try:
        for frame in frames:
            box, canvas, placement = frame['box'], frame['canvas'], frame['placement']
            identity = placement['id']; unlit = frame['unlit']
            kind = 'unlit' if unlit else 'lit'
            if colour_pipeline(scene,render,unlit) != pipelines[kind]:
                raise ValueError('Capture colour pipeline changed')
            frame_pipelines[identity] = kind
            width,height = canvas['size']; ppm = recipe['pixelsPerMetre']; q = box['rotation']
            rotation = Quaternion((q[3],*q[:3])); position = Vector(placement['position'])
            obj.matrix_world = C @ Matrix.LocRotScale(position,rotation,Vector(box['size']))
            colour = tuple(linear(v) for v in box['colour'])+(1,)
            lit_colour.default_value = unlit_colour.default_value = colour
            for value in section_colours: value.default_value = colour
            obj.data.materials.clear()
            obj.data.materials.append(unlit_material if unlit else
                section_surface if identity in section['doorwayJambs'] else lit_material)
            for polygon in obj.data.polygons: polygon.material_index = 0
            if identity in section['wallBaseUpFaces']:
                obj.data.materials.append(section_surface)
                upper = [p for p in obj.data.polygons if (rotation@p.normal).y > .9999]
                if len(upper)!=1: raise ValueError('Section base needs one runtime-up face')
                upper[0].material_index = 1
            left,top = canvas['projectedOrigin']
            centre = position+right*((left+width/2)/ppm)+up*((top-height/2)/ppm)
            matrix = Matrix((right,up,back)).transposed().to_4x4(); matrix.translation = centre+back*40
            camera.matrix_world = C@matrix; camera.data.ortho_scale = height/ppm
            scene.render.resolution_x,scene.render.resolution_y = width,height
            owner = owners[identity]; replaced = physical.get(owner['physicalID'])
            try:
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
                scene.render.filepath = str(folder/(frame['id']+'.png'))
                bpy.ops.render.render(write_still=True)
            finally:
                if replaced: replaced.hide_render = physical_state[owner['physicalID']][0]
    finally:
        mesh = obj.data; lens = camera.data
        bpy.data.objects.remove(obj,do_unlink=True); bpy.data.objects.remove(camera,do_unlink=True)
        bpy.data.meshes.remove(mesh); bpy.data.cameras.remove(lens)
        for material in (lit_material,unlit_material,section_surface): bpy.data.materials.remove(material)
        colour_pipeline(scene,render)
    if physical_state != {key:(o.hide_render,o.visible_shadow,o.visible_diffuse) for key,o in physical.items()}:
        raise ValueError('Section appearance changed static physical light blocking')
    return {'maximumProjectionErrorPixels':maximum_error,'colourPipelines':pipelines,
            'frameColourPipelines':frame_pipelines,'sectionAppearance':section}


def main():
    assert bpy.app.background, 'Use a separate headless process'
    job_path = Path(sys.argv[sys.argv.index('--')+1]); job = json.loads(job_path.read_text())
    recipe, render = job['recipe'], job['recipe']['render']
    before = fingerprints(ROOT)
    scene, collection, physical, record = prepare(ROOT)
    placements = [frame['placement'] for frame in job['frames']]
    owners = capture_owners(scene, physical, placements, ROOT)
    world = json.loads((ROOT/'apple/sources/content/house-level.json').read_text())
    section = appearance.section_appearance(world,placements)
    control = job.get('control', 'lit')
    if control not in ('lit', 'no-sun', 'no-candles'):
        raise ValueError('Unknown physical lighting control')
    for obj in collection.objects:
        if obj.type == 'LIGHT':
            if control == 'no-sun' and obj.data.type == 'SUN': obj.hide_render = True
            if control == 'no-candles' and obj.data.type == 'SPOT': obj.hide_render = True
    captured = capture_frames(scene,collection,physical,job['frames'],recipe,owners,section,job_path.parent)
    if fingerprints(ROOT) != before: raise ValueError('Authored source changed during capture')
    record.update(mode='placed-physical-house-sprites', frames=len(job['frames']),
                  **captured, exposure=scene.view_settings.exposure,
                  captureOwners=owners, coplanarShadowOwnersRejected=True, unlitSurface='emission-only',
                  cameraHiddenPhysicalOccluders=True, shadows=True, control=control,
                  sourceUnchanged=True, inputs=before, blenderVersion=bpy.app.version_string)
    (job_path.parent/'render-record.json').write_text(json.dumps(record,sort_keys=True)+'\n')


if __name__ == '__main__':
    main()
