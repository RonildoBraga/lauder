#!/usr/bin/env python3
"""Portable fixed-camera house sprite validation. Never builds, bakes or changes assets."""
import hashlib
import itertools
import json
import math
import re
import struct
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png import alpha_bounds, read

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "blender"))
from lighting.profile import PROFILE_TOOL, resolve_recipe
OUTPUT = 'sprites/atlas/environment/house'
RECIPE = 'sprites/environment/house.json'
TOOLS = [RECIPE, 'sprites/scripts/house-export.py', 'sprites/scripts/house-bake.py',
         'sprites/scripts/house-validate.py', 'sprites/scripts/png.py',
         'sprites/scripts/export.py', 'sprites/scripts/validate.py',
         'blender/animations/mannequin/verify.py',
         'blender/levels/house/house.blend', 'blender/levels/house/manifest.json',
         'blender/levels/house/export.py', 'blender/levels/house/level.py',
         'blender/levels/house/shell.py', 'blender/levels/house/wall_shell.py',
         'apple/sources/content/house-level.json']
TOOLS += [PROFILE_TOOL, "blender/lighting/house/source.py", "blender/lighting/house/house-lighting.blend"]
CODE = ['apple/sources/world/EnvironmentPresentation.swift', 'apple/sources/world/DuelStage.swift',
        'apple/sources/world/SealedSectionPresentation.swift', 'apple/sources/gameplay/DungeonLayout.swift',
        'apple/sources/content/WorldDefinition.swift', 'apple/sources/world/WorldPresentationDefinition.swift',
        'apple/sources/world/GameWorld.swift', 'apple/sources/world/EnvironmentSprites.swift']


def require(value, reason):
    if not value:
        raise ValueError('House sprites: ' + reason)


def canonical(value):
    return (json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False) + '\n').encode()


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def build_sources(root=ROOT):
    """Freeze this geometry producer's actual build, not a reusable prebuilt app."""
    root = Path(root)
    files = [root/name for name in ('apple/Lauder.xcodeproj/project.pbxproj',
             'apple/Lauder.xcodeproj/xcshareddata/xcschemes/Lauder.xcscheme',
             'apple/sources/app/Info.plist', 'apple/scripts/house-pilot',
             'apple/scripts/play', 'apple/scripts/playtest')]
    files += sorted((root/'apple/sources').rglob('*.swift'))
    result = {str(path.relative_to(root)):sha(path) for path in files}
    require(set(CODE) <= set(result), 'missing geometry producer source')
    return result


def geometry_binding(path, root=ROOT):
    """Consume the current-build receipt beside the exported layout; never relabel old code."""
    path = Path(path)
    receipt = path.parent/'input-binding.json'
    require(receipt.is_file(), 'geometry requires its current-build input-binding.json')
    record = json.loads(receipt.read_text())
    require(isinstance(record,dict), 'geometry receipt format')
    require(record.get('geometryProducer') == 'current-source-debug-build'
            and record.get('buildSourceSHA256') == build_sources(root), 'geometry build sources changed')
    require(record.get('geometrySHA256') == sha(path), 'geometry differs from its build receipt')
    level = 'apple/sources/content/house-level.json'
    require(isinstance(record.get('contentSHA256'),dict)
            and record['contentSHA256'].get(level) == sha(Path(root)/level), 'geometry level content changed')
    code = record.get('suppliedCodeSHA256')
    require(isinstance(code,dict) and code and record.get('installedCodeSHA256') == code
            and all(isinstance(name,str) and isinstance(value,str) and re.fullmatch('[0-9a-f]{64}',value)
                    for name,value in code.items()), 'geometry executable binding')
    require(isinstance(record.get('capturePayloads'),list) and record['capturePayloads']
            and all(isinstance(name,str) for name in record['capturePayloads'])
            and set(record['capturePayloads']) <= set(code), 'geometry Debug capture payload')
    expected = {name:record['buildSourceSHA256'][name] for name in CODE}
    require(record.get('codeProvenance') == expected, 'geometry source provenance')
    return expected


def vector(value, count):
    return isinstance(value, list) and len(value) == count and all(
        type(v) in (float, int) and math.isfinite(v) for v in value)


def geometry(value):
    require(isinstance(value, dict) and set(value) == {'version', 'boxes'} and value['version'] == 1,
            'source snapshot format')
    boxes = value['boxes']
    require(isinstance(boxes, list) and 0 < len(boxes) <= 1024, 'source box count')
    names = set()
    for box in boxes:
        require(set(box) == {'id', 'size', 'position', 'rotation', 'colour', 'unlit'}, 'source fields')
        require(isinstance(box['id'], str) and box['id'] and box['id'] not in names, 'unique source owner')
        names.add(box['id'])
        require(vector(box['size'], 3) and all(v > 0 for v in box['size']), 'positive source size')
        require(vector(box['position'], 3) and vector(box['rotation'], 4), 'finite source transform')
        require(abs(sum(v*v for v in box['rotation']) - 1) < .00001, 'unit source rotation')
        require(vector(box['colour'], 3) and all(0 <= v <= 1 for v in box['colour']), 'source colour')
        require(type(box['unlit']) is bool, 'source lighting kind')
    require(boxes == sorted(boxes, key=lambda b: b['id']), 'stable source owner order')
    return value


def archetype(box):
    values = {key: box[key] for key in ('id', 'position', 'size', 'rotation', 'colour', 'unlit')}
    return 'house-' + hashlib.sha256(canonical(values)).hexdigest()[:24]


def rotate(q, v):
    x, y, z, w = q
    u = (x, y, z)
    cross = lambda a,b: (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
    a = cross(u,v); b = cross(u,a)
    return [v[i] + 2*(w*a[i] + b[i]) for i in range(3)]


def corners(box):
    for signs in itertools.product((-.5,.5), repeat=3):
        yield rotate(box['rotation'], [a*b for a,b in zip(signs,box['size'])])


def project(point, recipe):
    pitch, yaw = (math.radians(recipe['camera'][key]) for key in ('pitchDegrees','yawDegrees'))
    axes = [(math.cos(yaw),0,-math.sin(yaw)),
            (-math.sin(yaw)*math.sin(pitch),math.cos(pitch),-math.cos(yaw)*math.sin(pitch))]
    return [sum(a*b for a,b in zip(point,axis)) * recipe['pixelsPerMetre'] for axis in axes]


def section_appearance(world, boxes):
    """Use exported cutaway/doorway ownership, not asset-name exceptions or a second layout."""
    environment,stage = (world['presentation'][name] for name in ('environment','stage'))
    nodes = {n['id']:n for n in environment['nodes']}
    by_sprite = {n['spriteID']:n for n in environment['nodes'] if n['spriteID'] is not None}
    pieces = {p['node'] for p in environment['section']['pieces']}
    placed = {box['id']:box for box in boxes}
    bases = []
    for top in environment['wallTops']:
        parent = nodes[top['node']]
        if not top['building'] or parent['spriteID'] not in placed: continue
        matches = []
        for identity,node in by_sprite.items():
            if identity not in placed or node['id'] not in pieces or node['parent'] != parent['parent']: continue
            box = placed[identity]
            points = [[a+b for a,b in zip(point,box['position'])] for point in corners(box)]
            low,high = ([f(p[i] for p in points) for i in range(3)] for f in (min,max))
            if all(abs(low[i]-top['minimum'][i])<.00005 and abs(high[i]-top['maximum'][i])<.00005 for i in (0,2)) \
                    and abs(high[1]-top['minimum'][1])<.00005 and low[1]<high[1]:
                matches.append(identity)
        starts_at_cut = any(abs(top['minimum'][1]-level)<.00005 for level in top['cut']['levels'])
        require(len(matches)==(1 if starts_at_cut else 0),
                'a wall starting at its cut requires one base; a floating header must retain its opening')
        bases += matches
    jambs = []
    for doorway in stage['doorways']:
        children = [n for n in stage['nodes'] if n['parent']==doorway and n['box'] is not None
                    and not n['box']['unlit'] and n['spriteID'] in placed]
        if not children: continue
        low,high = (f(n['position'][0] for n in children) for f in (min,max))
        edges = [n['spriteID'] for n in children if abs(n['position'][0]-low)<.00005
                 or abs(n['position'][0]-high)<.00005]
        require(high-low>.0001 and len(edges)==2, 'doorway requires two distinct stone edge owners')
        jambs += edges
    return {'wallBaseUpFaces':sorted(bases),'doorwayJambs':sorted(jambs),
            'cameraOnly':True,'nonCameraSurface':'principled','physicalOccludersPreserved':True}


def canvas(box, recipe):
    points = [project(p,recipe) for p in corners(box)]
    pad = recipe['canvasPaddingPixels']
    left = math.floor(min(p[0] for p in points))-pad
    right = math.ceil(max(p[0] for p in points))+pad
    bottom = math.floor(min(p[1] for p in points))-pad
    top = math.ceil(max(p[1] for p in points))+pad
    return {'size':[right-left,top-bottom], 'pivot':[-left,top], 'projectedOrigin':[left,top]}


def validate(root=None, folder=None):
    root = Path(root or ROOT)
    folder = Path(folder or root / OUTPUT)
    recipe = resolve_recipe(json.loads((root / RECIPE).read_text()), root)
    data = json.loads((folder / 'house-sprites.json').read_text())
    require(data['version'] == 1 and data['recipe'] == recipe and data['mipmaps'] is False, 'recipe/schema')
    require(data['camera'] == recipe['camera'] == {'pitchDegrees':35,'yawDegrees':45}
            and data['pixelsPerMetre'] == recipe['pixelsPerMetre'] == 40, 'fixed camera/scale')
    source = geometry({'version':1,'boxes':[{k:v for k,v in i.items() if k != 'archetype'}
                                           for i in data['instances']]})
    require(hashlib.sha256(canonical(source)).hexdigest() == data['sourceSnapshotSHA256'], 'snapshot hash')
    for name in TOOLS:
        require(data['inputs'].get(name) == sha(root/name), 'capture input changed: ' + name)
    require(set(data['inputs']) == set(TOOLS), 'complete capture input set')
    provenance = data['codeProvenance']
    require(set(provenance) == set(CODE) and all(re.fullmatch('[0-9a-f]{64}', value)
            for value in provenance.values()), 'capture-time scene source identities')
    pages = data['pages']; frames = data['frames']
    require(0 < len(pages) <= 8 and 0 < len(frames) <= 512, 'bounded capture counts')
    images = []
    for index,page in enumerate(pages):
        require(page['file'] == f'house-sprites-{index}.png', 'page identity')
        path = folder/page['file']; width,height,pixels = read(path)
        require([width,height] == page['size'] and sha(path) == page['sha256'], 'page dimensions/SHA')
        images.append((width,height,pixels))
    logical = sum(w*h*4 for w,h,_ in images)
    require(logical == data['rgba8BaseBytes'] <= recipe['maximumRGBABytes'] == 32*1024*1024,
            'logical RGBA budget')
    require({p.name for p in folder.iterdir() if p.is_file()}
            == {'house-sprites.json'} | {p['file'] for p in pages}, 'only declared runtime files')
    expected = {archetype(b):b for b in source['boxes']}
    require(len({f['id'] for f in frames}) == len(frames) and {f['id'] for f in frames} == set(expected),
            'exact used archetypes')
    for instance in data['instances']:
        require(instance['archetype'] == archetype(instance), 'instance archetype identity')
    occupied = [[] for _ in pages]
    for frame in frames:
        box = expected[frame['id']]
        require(frame['box'] == {'name':frame['id'],'position':[0,0,0],
                **{key:box[key] for key in ('size','rotation','colour')}}
                and frame['unlit'] == box['unlit'] and frame['placement'] == box['position'],
                'capture-matched geometry and lighting placement')
        capture = canvas(box,recipe)
        require(frame['sourceSize'] == capture['size'], 'fixed source canvas')
        r=frame['rect']; c=frame['crop']; page=frame['page']
        require(type(page) is int and page in range(len(pages)) and len(r)==len(c)==4
                and all(type(v) is int for v in r+c), 'frame coordinates')
        width,height,pixels=images[page]
        require(r[0]>=0 and r[1]>=0 and r[2]>0 and r[3]>0
                and r[0]+r[2]<=width and r[1]+r[3]<=height, 'packed bounds')
        require(c[0]>=0 and c[1]>=0 and c[2:]==r[2:]
                and c[0]+c[2]<=capture['size'][0] and c[1]+c[3]<=capture['size'][1], 'crop bounds')
        require(frame['pivot'] == [capture['pivot'][i]-c[i] for i in range(2)], 'crop preserves pivot')
        for other in occupied[page]:
            require(r == other or r[0]+r[2]<=other[0] or other[0]+other[2]<=r[0]
                    or r[1]+r[3]<=other[1] or other[1]+other[3]<=r[1], 'overlapping frames')
        occupied[page].append(r)
        payload = b''.join(pixels[((r[1]+row)*width+r[0])*4:((r[1]+row)*width+r[0]+r[2])*4] for row in range(r[3]))
        require(frame.get('pixelsSHA256') == hashlib.sha256(payload).hexdigest(), 'captured pixel payload digest')
        bounds=alpha_bounds(width,height,pixels,r)
        require(bounds is not None and bounds==frame['alphaBounds'], 'actual visible alpha')
        require(any(pixels[((r[1]+y)*width+r[0]+x)*4+3] >= 128
                    for y in range(r[3]) for x in range(r[2])), 'no pixels survive runtime alpha-test threshold')
        require(bounds[0]>=1 and bounds[1]>=1 and bounds[2]<=r[2]-1 and bounds[3]<=r[3]-1,
                'transparent alpha-test packing border')
    capture=data['capture']
    expected_lit={key:recipe['render'][key] for key in ('viewTransform','look','gamma','displayDevice')}
    expected_lit.update(exposure=struct.unpack('>f',struct.pack('>f',recipe['render']['exposure']))[0],denoising=True)
    expected_unlit={'viewTransform':'Standard','look':'None','exposure':0,'gamma':1,'displayDevice':'sRGB','denoising':False}
    require(capture.get('colourPipelines')=={'lit':expected_lit,'unlit':expected_unlit}
            and all(type(p[key]) in (int,float) for p in capture['colourPipelines'].values()
                    for key in ('exposure','gamma')), 'actual lit/unlit colour pipelines')
    require(capture.get('frameColourPipelines')=={b['id']:'unlit' if b['unlit'] else 'lit' for b in source['boxes']},
            'each frame uses its declared colour pipeline')
    require(capture.get('sectionAppearance')==section_appearance(
                json.loads((root/'apple/sources/content/house-level.json').read_text()),source['boxes']),
            'camera-only authored section appearance ownership')
    require(capture['exposure'] == struct.unpack('>f', struct.pack('>f', recipe['render']['exposure']))[0],
            'actual capture exposure mismatch')
    require(capture['mode']=='placed-physical-house-sprites' and capture['frames']==len(frames)
            and capture['maximumProjectionErrorPixels']<=.02 and capture['shadows'] is True
            and capture['control']=='lit' and capture['cameraHiddenPhysicalOccluders'] is True
            and capture['sourceUnchanged'] is True and capture['bakeSUNShadows'] is True
            and capture['dynamicActorsDoorsAndHelpersExcluded'] is True
            and capture['coplanarShadowOwnersRejected'] is True
            and capture['unlitSurface']=='emission-only'
            and capture['engine']=='CYCLES' and capture['samples']==recipe['render']['samples'],
            'actual physical lighting/camera evidence')
    owners = capture['captureOwners']
    require(set(owners) == {b['id'] for b in source['boxes']}, 'complete saved physical owner map')
    for owner in owners.values():
        require(set(owner) == {'sourceID','physicalID','kind'}
                and isinstance(owner['sourceID'], str) and bool(owner['sourceID'])
                and owner['kind'] in {'physical-environment','stage-presentation',
                                      'presentation-helper','generated-section-cap'}
                and ((isinstance(owner['physicalID'], str) and bool(owner['physicalID']))
                     if owner['kind']=='physical-environment' else owner['physicalID'] is None),
                'explicit physical source or excluded presentation owner')
    return {'pages':len(pages),'frames':len(frames),'instances':len(source['boxes']),
            'rgba8BaseBytes':logical,'targetBytes':recipe['targetRGBABytes'],
            'maximumBytes':recipe['maximumRGBABytes']}


if __name__ == '__main__':
    print(json.dumps(validate(),sort_keys=True))
