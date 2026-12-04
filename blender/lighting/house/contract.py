"""Portable provenance and bounded floor-field checks; never opens Blender or repairs data."""
import json
import math
from pathlib import Path
import struct
import sys
from source import ROOT, WORLD, FIELD, RECEIPT, fingerprints, digest

sys.path.insert(0,str(ROOT/'blender'))
from lighting.profile import resolve_recipe

RECIPE = 'sprites/environment/house.json'


def require(ok,message):
    if not ok:raise ValueError('Sprite lighting: '+message)


def colour(value):
    return isinstance(value,list) and len(value)==3 and all(type(v) in (float,int) and math.isfinite(v) and 0<=v<=1 for v in value)


def field_inputs(root=ROOT):
    return {**fingerprints(root), RECIPE:digest(root/RECIPE)}


def render_settings(root=ROOT):
    return resolve_recipe(json.loads((root/RECIPE).read_text()),root)['render']


def validate_render(record,render):
    for key in ('exposure','gamma'):
        expected=struct.unpack('>f',struct.pack('>f',render[key]))[0]
        actual=record.get(key)
        require(type(actual) in (float,int) and math.isfinite(actual) and actual==expected,
                'actual '+key+' differs from resolved recipe')
    for key in ('viewTransform','look','displayDevice','engine','samples'):
        require(type(record.get(key)) is type(render[key]) and record[key]==render[key],
                'actual '+key+' differs from resolved recipe')


def floor_colours_from_png(width,height,pixels):
    """PNG rows run top-to-bottom; probe V0 is low runtime Z, so world rows run in reverse."""
    require(type(width) is int and type(height) is int and width>0 and height>0
            and isinstance(pixels,(bytes,bytearray)) and len(pixels)==width*height*4,'probe PNG payload')
    return [[round(pixels[((height-1-row)*width+col)*4+channel]/255,6) for channel in range(3)]
            for row in range(height) for col in range(width)]


def validate(data,world):
    require(set(data)=={'version','outsideColour','minimum','floors'}
            and type(data['version']) is int and data['version']==1,'schema')
    require(colour(data['outsideColour']) and type(data['minimum']) in (float,int)
            and math.isfinite(data['minimum']) and 0<=data['minimum']<=1,'bounded colour/minimum')
    declared = sorted(level['id'] for level in world['layout']['levels'])
    require(declared and len(declared)==len(set(declared))
            and [f['level'] for f in data['floors']]==declared
            and all(type(f['level']) is int for f in data['floors']),'declared unique ordered floors')
    for floor in data['floors']:
        require(set(floor)=={'level','origin','cellSize','width','height','colours','valid'},'floor fields')
        w,h=floor['width'],floor['height']
        require(type(w) is int and type(h) is int and 2<=w<=128 and 2<=h<=128 and w*h<=10_000,'field allocation')
        require(isinstance(floor['origin'],list) and len(floor['origin'])==2
                and all(type(v) in (float,int) and math.isfinite(v) and abs(v)<=100 for v in floor['origin'])
                and type(floor['cellSize']) in (float,int) and .1<=floor['cellSize']<=2,'sample coordinates')
        require(len(floor['colours'])==len(floor['valid'])==w*h and all(colour(c) for c in floor['colours'])
                and all(type(v) is bool for v in floor['valid']) and any(floor['valid']),'sample payloads')
        loX,loZ,hiX,hiZ=world['layout']['buildingBounds'];cell=floor['cellSize']
        require(floor['origin']==[loX+cell/2,loZ+cell/2]
                and w==math.ceil((hiX-loX)/cell) and h==math.ceil((hiZ-loZ)/cell),'canonical floor extent')
        level=next(i for i in world['layout']['levels'] if i['id']==floor['level'])
        for row in range(h):
            for col in range(w):
                x,z=floor['origin'][0]+col*cell,floor['origin'][1]+row*cell
                contains=lambda r:r[0]<=x<=r[2] and r[1]<=z<=r[3]
                expected=any(contains(r) for r in level['floors']) and not any(contains(i['bounds']) for i in level['walls'])
                require(floor['valid'][row*w+col]==expected,'floor/wall sample mask')
        require(any(max(c)>.01 for c,v in zip(floor['colours'],floor['valid']) if v),'positive candle response')
    return {'floors':len(declared),'cells':sum(f['width']*f['height'] for f in data['floors'])}


def verify(root=ROOT,directory=None):
    folder=Path(directory) if directory else None
    path=folder/'sprite-lighting.json' if folder else root/FIELD
    receipt=folder/'manifest.json' if folder else root/RECEIPT
    data=json.loads(path.read_text());record=json.loads(receipt.read_text())
    proof=validate(data,json.loads((root/WORLD).read_text()))
    require(record['inputs']==field_inputs(root) and record['sourceUnchanged'] is True,'saved source receipt')
    require(record['tools']=={n:digest(root/n) for n in ['blender/lighting/house/'+f for f in ('bake.py','contract.py','validate.py')]},'producer receipt')
    require(record['outputs']=={FIELD:digest(path)},'output receipt')
    validate_render(record,render_settings(root))
    require(record['engine']=='CYCLES' and record['samples']==64 and record['diffuseBounces']==4
            and record['maxBounces']==8 and record['bakeSUNShadows'] is True
            and len(record['candles'])==2*proof['floors'] and all(c['shadow'] is True for c in record['candles'])
            and record['dynamicActorsDoorsAndHelpersExcluded'] is True,'physical bake settings')
    require(record['probeIsolation']=={'onePlaneAtATime':True,'castsShadow':False,'diffuse':False,
                                      'glossy':False,'transmission':False,'volumeScatter':False,
                                      'normal':'runtime +Y'},'probe transport isolation')
    return {**proof,'bytes':path.stat().st_size}
