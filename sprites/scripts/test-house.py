#!/usr/bin/env python3
"""Offline capture/packing/geometry regressions; no Blender, Apple tools or canonical writes."""
import copy
import hashlib
import importlib.util
import json
import struct
from pathlib import Path
import tempfile
import unittest

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('house_validate',HERE/'house-validate.py')
house=importlib.util.module_from_spec(spec);spec.loader.exec_module(house)
spec=importlib.util.spec_from_file_location('house_export',HERE/'house-export.py')
export=importlib.util.module_from_spec(spec);spec.loader.exec_module(export)


class HouseTests(unittest.TestCase):
    def source(self):
        first={'id':'wall.a','size':[1,2,.3],'position':[2,1,-3],'rotation':[0,0,0,1],
               'colour':[.4,.5,.6],'unlit':False}
        second={**first,'id':'wall.b','position':[-7,1,2]}
        return {'version':1,'boxes':[first,second]}

    def fixture(self,folder):
        recipe=house.resolve_recipe(json.loads((house.ROOT/house.RECIPE).read_text()),house.ROOT)
        source=self.source();frames=export.plan(source,recipe);self.assertEqual(len(frames),2)
        frame=frames[0];width,height=frame['canvas']['size']
        pixels=bytearray(width*height*4)
        for y in range(2,height-2):
            for x in range(2,width-2):pixels[(y*width+x)*4:(y*width+x+1)*4]=bytes([90,130,150,255])
        export.write(folder/'house-sprites-0.png',width,height,pixels)
        data={'version':1,'recipe':recipe,'camera':recipe['camera'],'pixelsPerMetre':40,'mipmaps':False,
              'pages':[{'file':'house-sprites-0.png','size':[width,height],
                        'sha256':house.sha(folder/'house-sprites-0.png')}],
              'frames':[{'id':f['id'],'page':0,'rect':[0,0,width,height],'crop':[0,0,width,height],
                         'sourceSize':[width,height],'pivot':f['canvas']['pivot'],
                         'alphaBounds':[2,2,width-2,height-2],'box':f['box'],'unlit':False,
                         'placement':f['placement']['position'],
                         'pixelsSHA256':hashlib.sha256(pixels).hexdigest()} for f in frames],
              'instances':[{**b,'archetype':house.archetype(b)} for b in source['boxes']],
              'rgba8BaseBytes':width*height*4,'inputs':{n:house.sha(house.ROOT/n) for n in house.TOOLS},
              'sourceSnapshotSHA256':hashlib.sha256(house.canonical(source)).hexdigest(),
              'codeProvenance':{n:house.sha(house.ROOT/n) for n in house.CODE},
              'capture':{'mode':'placed-physical-house-sprites','frames':2,
                         'maximumProjectionErrorPixels':0,'shadows':True,'control':'lit',
                         'cameraHiddenPhysicalOccluders':True,'sourceUnchanged':True,
                         'bakeSUNShadows':True,'dynamicActorsDoorsAndHelpersExcluded':True,
                         'engine':'CYCLES','samples':64,'coplanarShadowOwnersRejected':True,'unlitSurface':'emission-only',
                         'captureOwners':{b['id']:{'sourceID':'visual.'+b['id'],
                           'physicalID':b['id'],'kind':'physical-environment'} for b in source['boxes']},
                         'exposure':struct.unpack('>f',struct.pack('>f',recipe['render']['exposure']))[0]}}
        (folder/'house-sprites.json').write_bytes(house.canonical(data))
        return data

    def test_distinct_world_placements_keep_independent_capture_identity(self):
        source=self.source();a,b=source['boxes']
        self.assertNotEqual(house.archetype(a),house.archetype(b))
        for field,value in [('size',[2,2,.3]),('rotation',[0,.70710678,0,.70710678]),
                            ('colour',[.4,.5,.7]),('unlit',True)]:
            self.assertNotEqual(house.archetype(a),house.archetype({**a,field:value}))

    def test_projected_source_bounds_are_invariant_under_instance_translation(self):
        recipe=json.loads((house.ROOT/house.RECIPE).read_text())
        a,b=self.source()['boxes'];self.assertEqual(house.canvas(a,recipe),house.canvas(b,recipe))
        canvas=house.canvas(a,recipe)
        for point in house.corners(a):
            x,y=house.project(point,recipe);x+=canvas['pivot'][0];y=canvas['pivot'][1]-y
            self.assertTrue(3<=x<=canvas['size'][0]-3 and 3<=y<=canvas['size'][1]-3)

    def test_complete_valid_fixture_and_meaningful_mutations(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp);baseline=self.fixture(folder)
            self.assertEqual(house.validate(folder=folder)['instances'],2)
            mutations=[lambda d:d['instances'].pop(),
                       lambda d:d['instances'][0].update(archetype='wrong'),
                       lambda d:d['frames'][0]['pivot'].__setitem__(0,99),
                       lambda d:d['frames'][0]['box']['size'].__setitem__(0,9),
                       lambda d:d['pages'][0].update(sha256='0'*64),
                       lambda d:d.update(rgba8BaseBytes=d['rgba8BaseBytes']+4),
                       lambda d:d['capture'].update(shadows=False),
                       lambda d:d['capture'].update(coplanarShadowOwnersRejected=False),
                       lambda d:d['capture'].update(unlitSurface='black-principled-with-emission'),
                       lambda d:d['capture']['captureOwners'].pop(next(iter(d['capture']['captureOwners']))),
                       lambda d:d['capture']['captureOwners'][next(iter(d['capture']['captureOwners']))].update(physicalID=None),
                       lambda d:d['capture'].update(exposure=0),
                       lambda d:d['capture'].update(bakeSUNShadows=False),
                       lambda d:d['capture'].update(cameraHiddenPhysicalOccluders=False),
                       lambda d:d['capture'].update(mode='whole-scene-backdrop'),
                       lambda d:d['inputs'].update({house.RECIPE:'0'*64}),
                       lambda d:d['frames'][0].update(alphaBounds=[0,0,1,1])]
            for mutate in mutations:
                data=copy.deepcopy(baseline);mutate(data)
                (folder/'house-sprites.json').write_bytes(house.canonical(data))
                with self.assertRaises((ValueError,KeyError)):house.validate(folder=folder)
            (folder/'house-sprites.json').write_bytes(house.canonical(baseline))
            (folder/'forgotten-comparison.json').write_text('{}')
            with self.assertRaises(ValueError):house.validate(folder=folder)

    def test_nonzero_alpha_below_runtime_threshold_is_not_visible(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp);data=self.fixture(folder)
            path=folder/'house-sprites-0.png';width,height,pixels=export.read(path)
            for index in range(3,len(pixels),4):
                if pixels[index]:pixels[index]=1
            export.write(path,width,height,pixels)
            data['pages'][0]['sha256']=house.sha(path)
            for f in data['frames']:f['pixelsSHA256']=hashlib.sha256(pixels).hexdigest()
            (folder/'house-sprites.json').write_bytes(house.canonical(data))
            with self.assertRaisesRegex(ValueError,'runtime alpha-test'):
                house.validate(folder=folder)

    def test_invalid_sources_cannot_silently_drop_house_parts(self):
        for mutate in [lambda s:s['boxes'].append(s['boxes'][0]),
                       lambda s:s['boxes'][0].update(rotation=[0,0,0,0]),
                       lambda s:s['boxes'][0].update(size=[0,1,1]),
                       lambda s:s['boxes'][0].update(position=[float('nan'),0,0])]:
            source=self.source();mutate(source)
            with self.assertRaises(ValueError):house.geometry(source)


if __name__=='__main__':unittest.main()
