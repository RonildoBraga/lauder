"""Read the retained linked rig into a disposable physical-lighting bake scene."""
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
SOURCE = 'blender/lighting/house/house-lighting.blend'
HOUSE = 'blender/levels/house/house.blend'
WORLD = 'apple/sources/content/house-level.json'
FIELD = 'apple/sources/content/sprite-lighting.json'
RECEIPT = 'blender/lighting/house/manifest.json'
INPUTS = [SOURCE, HOUSE, WORLD, 'blender/levels/house/manifest.json',
          'blender/levels/house/export.py', 'blender/levels/house/level.py',
          'blender/levels/house/shell.py', 'blender/levels/house/wall_shell.py',
          'blender/lighting/profile.py', 'blender/lighting/house/source.py']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def fingerprints(root=ROOT):
    return {name: digest(root/name) for name in INPUTS}


def prepare(root=ROOT):
    import bpy
    from mathutils import Matrix, Vector
    if not bpy.app.background:
        raise ValueError('Lighting capture requires a separate headless process')
    sys.path.insert(0,str(root/'blender/levels/house'))
    from level import verify as verify_level
    verify_level(root)
    bpy.ops.wm.open_mainfile(filepath=str(root/SOURCE), load_ui=False)
    scene = bpy.context.scene
    if len(bpy.data.libraries) != 1 or Path(bpy.path.abspath(bpy.data.libraries[0].filepath)).resolve() != root/HOUSE:
        raise ValueError('Lighting rig must link the canonical house exactly once')
    metadata = json.loads(scene['ld_house_lighting'])
    floor_ids = {item['id'] for item in json.loads((root/WORLD).read_text())['layout']['levels']}
    zones = { {-1:'cellar',0:'ground',1:'upper'}[identity] for identity in floor_ids }
    lights = {o.get('ld_id'): o for o in scene.objects if o.get('ld_kind') == 'house-light'}
    if metadata.get('version')!=1 or len(metadata.get('lights',[]))!=2*len(zones) \
            or len(lights) != 2*len(zones) or set(lights) != set(metadata['lights']):
        raise ValueError('Lighting rig must own two authored candles per declared floor')
    collection = bpy.data.collections.new('Disposable sprite bake')
    scene.collection.children.link(collection)
    helpers = set(bpy.data.collections['Presentation helpers'].all_objects)
    matrices = {}
    def authored(obj):
        if obj not in matrices:
            if obj.constraints or obj.modifiers:
                raise ValueError('Unsupported physical geometry constraint/modifier')
            matrix = obj.matrix_basis.copy()
            if obj.parent: matrix = authored(obj.parent) @ obj.matrix_parent_inverse @ matrix
            if matrix.to_3x3().determinant() <= 0:
                raise ValueError('Physical source must have positive nonsingular transforms')
            matrices[obj] = matrix
        return matrices[obj]
    physical = {}
    for obj in list(scene.objects):
        if obj.type != 'MESH' or obj.get('ld_kind') != 'visual' or obj.get('ld_domain') != 'environment' \
                or obj in helpers or obj.get('ld_runtime_id') == 'environment.void':
            continue
        copy = obj.copy(); copy.data = obj.data.copy(); copy.parent = None
        copy.matrix_world = authored(obj)
        copy.hide_render = False; copy.hide_viewport = False; copy.hide_set(False)
        copy.visible_camera = False; copy.visible_shadow = True; copy.visible_diffuse = True
        collection.objects.link(copy)
        physical[obj['ld_runtime_id']] = copy
    suns, candle_records = {}, []
    source_shadows = {}
    for obj in list(scene.objects):
        identity = obj.get('ld_id')
        if obj.type != 'LIGHT' or identity not in {'lighting.key', 'lighting.fill'} | set(lights):
            continue
        copy = obj.copy(); copy.data = obj.data.copy(); copy.parent = None
        copy.matrix_world = authored(obj)
        copy.hide_render = False; copy.hide_viewport = False; copy.hide_set(False)
        if obj.data.type == 'SUN': source_shadows[identity] = bool(obj.data.use_shadow)
        copy.data.use_shadow = True
        collection.objects.link(copy)
        if identity in lights:
            if copy.data.type != 'SPOT' or obj.get('ld_zone') not in zones:
                raise ValueError('Expected authored floor-owned candle spotlight')
            candle_records.append({'id': identity, 'zone': obj['ld_zone'], 'energy': copy.data.energy,
                                   'colourLinear': list(copy.data.color), 'shadow': True})
        else:
            if copy.data.type != 'SUN': raise ValueError('Expected authored sunset SUN')
            suns[identity.split('.')[-1]] = copy
    if len(physical) < 20 or set(suns) != {'key', 'fill'}:
        raise ValueError('Missing physical shell or sunset source')
    if any(sum(c['zone']==zone for c in candle_records)!=2 for zone in zones):
        raise ValueError('Lighting source must own exactly two candles on each floor')
    for layer in bpy.context.view_layer.layer_collection.children:
        if layer.collection != collection: layer.exclude = True
    scene.world = bpy.data.worlds.new('Black sprite bake world'); scene.world.use_nodes = True
    scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0
    scene.render.engine = 'CYCLES'; scene.cycles.device = 'CPU'
    scene.cycles.samples = 64; scene.cycles.seed = 0
    scene.cycles.use_adaptive_sampling = False; scene.cycles.use_denoising = True
    scene.cycles.diffuse_bounces = 4; scene.cycles.max_bounces = 8
    scene.render.film_transparent = True; scene.render.use_motion_blur = False
    scene.render.use_compositing = False; scene.render.use_sequencer = False
    scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'; scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    scene.render.dither_intensity = 0; scene.render.threads_mode = 'FIXED'; scene.render.threads = 4
    scene.display_settings.display_device = 'sRGB'; scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'; scene.view_settings.exposure = 1
    scene.view_settings.gamma = 1
    bpy.context.view_layer.update()
    return scene, collection, physical, {'sourceSUNShadows': source_shadows,
            'bakeSUNShadows': True, 'candles': sorted(candle_records, key=lambda i:i['id']),
            'physicalParts': len(physical), 'dynamicActorsDoorsAndHelpersExcluded': True,
            'engine': 'CYCLES', 'samples': scene.cycles.samples, 'diffuseBounces': 4,
            'maxBounces': 8, 'exposure': scene.view_settings.exposure,
            'viewTransform': scene.view_settings.view_transform, 'look': scene.view_settings.look}


def capture_owners(scene, physical, placements, root=ROOT):
    """Bridge exported sprite identities to saved source owners; never infer names or geometry."""
    import bpy
    world = json.loads((root/WORLD).read_text())
    declared = {node['spriteID']: (domain, node)
                for domain in ('environment', 'stage')
                for node in world['presentation'][domain]['nodes'] if node['spriteID'] is not None}
    saved = {}
    copies = set(physical.values())
    for obj in scene.objects:
        if obj in copies: continue
        identity = obj.get('ld_sprite_id')
        if identity is None: continue
        if identity in saved: raise ValueError('Duplicate saved sprite source identity')
        saved[identity] = obj
    if set(saved) != set(declared): raise ValueError('Saved/exported sprite source identities differ')
    section = world['presentation']['environment']['section']
    cap_id = 'environment.section.' + section['id'] + '.cap'
    if {box['id'] for box in placements} != set(declared) | {cap_id}:
        raise ValueError('Capture must cover every saved sprite owner and the generated section cap')
    helpers = set(bpy.data.collections['Presentation helpers'].all_objects)
    result = {}
    for box in placements:
        identity = box['id']
        if identity == cap_id:
            low, high = section['definition']['minimum'], section['definition']['maximum']
            expected = {'size': [high[0]-low[0], .04, high[2]-low[2]],
                        'position': [(low[0]+high[0])/2, low[1], (low[2]+high[2])/2],
                        'rotation': [0, 0, 0, 1], 'colour': section['capColour']}
            if not box['unlit'] or any(abs(a-b) > .00001 for key, values in expected.items()
                                      for a,b in zip(box[key], values)):
                raise ValueError('Generated cap differs from its authored section definition')
            result[identity] = {'sourceID': section['id'], 'physicalID': None, 'kind': 'generated-section-cap'}
            continue
        domain, node = declared[identity]; obj = saved[identity]
        if obj.get('ld_runtime_id') != node['id'] or obj.get('ld_domain') != domain:
            raise ValueError('Saved sprite identity differs from its exported source owner')
        if domain == 'stage': kind = 'stage-presentation'
        elif obj in helpers: kind = 'presentation-helper'
        else: kind = 'physical-environment'
        physical_id = node['id'] if kind == 'physical-environment' else None
        if physical_id is not None and physical_id not in physical:
            raise ValueError('Declared static sprite source lacks its physical shadow owner')
        if physical_id is None and node['id'] in physical:
            raise ValueError('Dynamic/helper sprite unexpectedly contributes permanent shadows')
        result[identity] = {'sourceID': obj['ld_id'], 'physicalID': physical_id, 'kind': kind}
    return result


def coincident_meshes(target, physical, tolerance=.00005):
    """Reject a second shadow caster on a captured surface, including Float32-rounded owners."""
    from mathutils import Vector
    target_points = [target.matrix_world @ Vector(point) for point in target.bound_box]
    def coincides(obj):
        points = [obj.matrix_world @ Vector(point) for point in obj.bound_box]
        return all(any((a-b).length <= tolerance for b in points) for a in target_points) \
            and all(any((a-b).length <= tolerance for b in target_points) for a in points)
    return [identity for identity,obj in physical.items() if not obj.hide_render and coincides(obj)]
