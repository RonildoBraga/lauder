#!/usr/bin/env python3
"""Capture isolated actual house parts at the fixed camera; publish only validated pages."""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from png import alpha_bounds, bleed, read, write
from export import layout, crop_bounds, crop_pixels, identical_pixels
spec=importlib.util.spec_from_file_location('house_validate',Path(__file__).with_name('house-validate.py'))
house=importlib.util.module_from_spec(spec);spec.loader.exec_module(house)


def plan(source,recipe):
    boxes={house.archetype(b):b for b in source['boxes']}
    return [{'id':name,'clip':'house','direction':0,'sample':index,
             'box':{'name':name,'position':[0,0,0],**{k:box[k] for k in ('size','rotation','colour')}},
             'unlit':box['unlit'],'placement':box,'canvas':house.canvas(box,recipe)}
            for index,(name,box) in enumerate(sorted(boxes.items()))]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--layout',type=Path,required=True,help='actual EnvironmentPresentation sprite snapshot')
    parser.add_argument('--output',type=Path,required=True,help='fresh ignored local capture directory')
    parser.add_argument('--blender',type=Path,default=Path('/Applications/Blender.app/Contents/MacOS/Blender'))
    parser.add_argument('--publish',action='store_true')
    parser.add_argument('--plan-only',action='store_true',help='estimate full-canvas packing without rendering or writing; cropping can change packing')
    args=parser.parse_args()
    root=house.ROOT;recipe=house.resolve_recipe(json.loads((root/house.RECIPE).read_text()),root)
    code=house.geometry_binding(args.layout,root)
    source=house.geometry(json.loads(args.layout.read_text()))
    frames=plan(source,recipe)
    dimensions,_=layout(frames,{f['id']:f['canvas']['size'] for f in frames},recipe['maximumPageDimension'])
    if args.plan_only:
        print(json.dumps({'instances':len(source['boxes']),'archetypes':len(frames),
                          'fullCanvasPackingEstimateRGBABytes':sum(w*h*4 for w,h in dimensions),'pages':dimensions}))
        return
    folder=args.output.resolve()
    if not folder.is_relative_to((root/'.local').resolve()) or folder.exists():
        parser.error('Capture into a fresh ignored .local directory')
    folder.mkdir(parents=True)
    before={name:house.sha(root/name) for name in house.TOOLS}
    job={'recipe':recipe,'frames':frames}
    (folder/'job.json').write_bytes(house.canonical(job))
    with (folder/'blender.log').open('w') as stream:
        result=subprocess.run([str(args.blender),'--background','--factory-startup','--python-exit-code','1',
                               '--python',str(root/'sprites/scripts/house-bake.py'),'--',str(folder/'job.json')],
                              stdout=stream,stderr=subprocess.STDOUT)
    if result.returncode:
        raise ValueError('House capture failed; inspect private blender.log')
    if before!={name:house.sha(root/name) for name in house.TOOLS}:
        raise ValueError('A pixel-producing input changed during capture')
    if code!={name:house.sha(root/name) for name in house.CODE}:
        raise ValueError('Scene source changed during capture')
    images={};crops={};sizes={}
    for frame in frames:
        width,height,pixels=read(folder/(frame['id']+'.png'))
        if [width,height]!=frame['canvas']['size']:
            raise ValueError('Capture changed the fixed world scale')
        bounds=alpha_bounds(width,height,pixels)
        if bounds is None:
            raise ValueError('An actual house part rendered invisible')
        crop=crop_bounds(bounds,[width,height],recipe['packingGutterPixels'])
        expanded=bleed(width,height,pixels,recipe['transparentRGBBleedPixels'])
        image=crop_pixels(expanded,width,crop)
        # Colour bleeding changes transparent RGB only; opaque capture pixels remain exact.
        original=crop_pixels(pixels,width,crop)
        if any(original[i:i+4]!=image[i:i+4] for i in range(0,len(image),4) if original[i+3]):
            raise ValueError('Packing altered visible captured pixels')
        images[frame['id']]=image;crops[frame['id']]=crop;sizes[frame['id']]=crop[2:]
    unique, aliases = identical_pixels(frames, {name:(*sizes[name], image) for name,image in images.items()})
    dimensions,positions=layout(unique,sizes,recipe['maximumPageDimension'])
    positions={frame['id']:positions[aliases[frame['id']]] for frame in frames}
    logical=sum(w*h*4 for w,h in dimensions)
    if logical>recipe['maximumRGBABytes']:
        raise ValueError('Whole-house capture exceeds explicit32MiB bound; preserve failed output')
    stage=folder/'atlas';stage.mkdir()
    pages=[bytearray(w*h*4) for w,h in dimensions]
    metadata=[]
    for frame in frames:
        name=frame['id'];page,rect=positions[name];x,y,w,h=rect
        width=dimensions[page][0];image=images[name]
        for row in range(h):
            start=((y+row)*width+x)*4
            pages[page][start:start+w*4]=image[row*w*4:(row+1)*w*4]
        crop=crops[name];canvas=frame['canvas']
        metadata.append({'id':name,'page':page,'rect':rect,'crop':crop,'sourceSize':canvas['size'],
                         'pivot':[canvas['pivot'][i]-crop[i] for i in range(2)],
                         'alphaBounds':alpha_bounds(w,h,image),'box':frame['box'],'unlit':frame['unlit'],
                         'placement':frame['placement']['position'],
                         'pixelsSHA256':hashlib.sha256(image).hexdigest()})
    page_records=[]
    for index,(pixels,size) in enumerate(zip(pages,dimensions)):
        name=f'house-sprites-{index}.png';write(stage/name,*size,pixels)
        page_records.append({'file':name,'size':size,'sha256':house.sha(stage/name)})
    manifest={'version':1,'recipe':recipe,'camera':recipe['camera'],'pixelsPerMetre':recipe['pixelsPerMetre'],
              'mipmaps':False,'pages':page_records,'frames':metadata,'rgba8BaseBytes':logical,
              'instances':[{**b,'archetype':house.archetype(b)} for b in source['boxes']],
              'sourceSnapshotSHA256':hashlib.sha256(house.canonical(source)).hexdigest(),'inputs':before,
              'codeProvenance':code,
              'capture':json.loads((folder/'render-record.json').read_text()),
              'licence':'MIT; see LICENSE','measuredResidentBytes':None}
    (stage/'house-sprites.json').write_bytes(house.canonical(manifest))
    proof=house.validate(root=root,folder=stage)
    if args.publish:
        output=root/house.OUTPUT;output.mkdir(parents=True,exist_ok=True)
        previous={p for p in output.iterdir() if p.is_file()}
        if any(not (p.name=='house-sprites.json' or
                    (p.name.startswith('house-sprites-') and p.suffix=='.png')) for p in previous):
            raise ValueError('Refuse to replace an unrelated authored output')
        for path in stage.iterdir():shutil.copy2(path,output/path.name)
        for path in previous:
            if not (stage/path.name).exists():path.unlink()
        house.validate(root=root)
    print(json.dumps({**proof,'published':args.publish,'withinTarget':logical<=recipe['targetRGBABytes']},sort_keys=True))


if __name__=='__main__':main()
