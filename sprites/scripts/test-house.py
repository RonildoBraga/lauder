#!/usr/bin/env python3
"""Offline capture/packing/geometry regressions; no Blender, Apple tools or canonical writes."""
import copy
import contextlib
import hashlib
import importlib.machinery
import importlib.util
import io
import json
import struct
import subprocess
import sys
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('house_validate',HERE/'house-validate.py')
house=importlib.util.module_from_spec(spec);spec.loader.exec_module(house)
spec=importlib.util.spec_from_file_location('house_export',HERE/'house-export.py')
export=importlib.util.module_from_spec(spec);spec.loader.exec_module(export)
loader=importlib.machinery.SourceFileLoader('house_bridge_test',str(house.ROOT/'apple/scripts/house-pilot'))
bridge=importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name,loader));loader.exec_module(bridge)


class HouseTests(unittest.TestCase):
    def geometry_fixture(self,root):
        names=set(house.CODE)|{'apple/Lauder.xcodeproj/project.pbxproj',
            'apple/Lauder.xcodeproj/xcshareddata/xcschemes/Lauder.xcscheme','apple/sources/app/Info.plist',
            'apple/scripts/house-pilot','apple/scripts/play','apple/scripts/playtest'}
        for name in names:
            path=root/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_text('fixture '+name)
        for name in (house.RECIPE,'apple/sources/content/house-level.json'):
            path=root/name;path.parent.mkdir(parents=True,exist_ok=True)
            path.write_bytes((house.ROOT/name).read_bytes())
        path=root/'capture/geometry.json';path.parent.mkdir()
        path.write_bytes(house.canonical(self.source()))
        sources=house.build_sources(root)
        record={'geometryProducer':'current-source-debug-build','buildSourceSHA256':sources,
            'geometrySHA256':house.sha(path),'codeProvenance':{name:sources[name] for name in house.CODE},
            'contentSHA256':{'apple/sources/content/house-level.json':house.sha(root/'apple/sources/content/house-level.json')},
            'suppliedCodeSHA256':{'Lauder':'a'*64},'installedCodeSHA256':{'Lauder':'a'*64},
            'capturePayloads':['Lauder']}
        (path.parent/'input-binding.json').write_bytes(house.canonical(record))
        return path,record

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
        data['capture'].update(colourPipelines={
            'lit':{**{k:recipe['render'][k] for k in ('viewTransform','look','gamma','displayDevice')},
                   'exposure':data['capture']['exposure'],'denoising':True},
            'unlit':{'viewTransform':'Standard','look':'None','exposure':0,'gamma':1,'displayDevice':'sRGB','denoising':False}},
            frameColourPipelines={b['id']:'lit' for b in source['boxes']},
            sectionAppearance=house.section_appearance(
                json.loads((house.ROOT/'apple/sources/content/house-level.json').read_text()),source['boxes']))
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
                       lambda d:d['capture']['colourPipelines']['unlit'].update(exposure=.63),
                       lambda d:d['capture']['colourPipelines']['unlit'].update(viewTransform='AgX'),
                       lambda d:d['capture']['colourPipelines']['unlit'].update(denoising=True),
                       lambda d:d['capture']['colourPipelines']['lit'].update(look='None'),
                       lambda d:d['capture']['frameColourPipelines'].update({'wall.a':'unlit'}),
                       lambda d:d['capture']['sectionAppearance'].update(wallBaseUpFaces=['unowned']),
                       lambda d:d['capture']['sectionAppearance'].update(physicalOccludersPreserved=False),
                       lambda d:d['capture']['sectionAppearance'].update(nonCameraSurface='emission'),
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

    def test_geometry_capture_receipt_binds_current_sources_executable_and_layout(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);path,baseline=self.geometry_fixture(root)
            receipt=path.parent/'input-binding.json'
            self.assertEqual(house.geometry_binding(path,root),baseline['codeProvenance'])
            mutations=[lambda r:r.update(geometryProducer='prebuilt-app'),
                lambda r:r.update(geometrySHA256='0'*64),
                lambda r:r.pop('contentSHA256'),
                lambda r:r.update(contentSHA256=[]),
                lambda r:r['contentSHA256'].clear(),
                lambda r:r['contentSHA256'].update({'apple/sources/content/house-level.json':'0'*64}),
                lambda r:r['buildSourceSHA256'].pop('apple/sources/world/GameWorld.swift'),
                lambda r:r['buildSourceSHA256'].update({'apple/sources/world/EnvironmentSprites.swift':'0'*64}),
                lambda r:r['codeProvenance'].update({'apple/sources/world/GameWorld.swift':'0'*64}),
                lambda r:r['installedCodeSHA256'].update(Lauder='0'*64),
                lambda r:r.update(capturePayloads=[])]
            for mutate in mutations:
                record=copy.deepcopy(baseline);mutate(record);receipt.write_bytes(house.canonical(record))
                with self.assertRaises(ValueError):house.geometry_binding(path,root)
            receipt.write_bytes(house.canonical(baseline))
            payload=path.read_bytes();path.write_bytes(payload+b' ')
            with self.assertRaisesRegex(ValueError,'geometry differs'):house.geometry_binding(path,root)
            path.write_bytes(payload)
            source=root/'apple/sources/world/EnvironmentSprites.swift';source.write_text('changed source')
            with self.assertRaisesRegex(ValueError,'build sources changed'):house.geometry_binding(path,root)
            source.write_text('fixture apple/sources/world/EnvironmentSprites.swift')
            (root/'apple/sources/world/NewGeometry.swift').write_text('new compiled source')
            with self.assertRaisesRegex(ValueError,'build sources changed'):house.geometry_binding(path,root)
            receipt.unlink()
            with self.assertRaisesRegex(ValueError,'input-binding.json'):house.geometry_binding(path,root)

    def test_changed_level_is_rejected_before_capture_without_changing_code_or_geometry(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);path,record=self.geometry_fixture(root)
            level=root/'apple/sources/content/house-level.json'
            data=json.loads(level.read_text())
            data['layout']['doorways'][0]['centre'][0] += .25
            level.write_bytes(house.canonical(data))
            self.assertEqual(house.build_sources(root),record['buildSourceSHA256'])
            self.assertEqual(house.sha(path),record['geometrySHA256'])
            output=root/'.local/stale-capture'
            with patch.object(export.house,'ROOT',root),patch.object(export.subprocess,'run') as run,\
                 patch.object(sys,'argv',['house-export','--layout',str(path),'--output',str(output)]):
                with self.assertRaisesRegex(ValueError,'geometry level content changed'):export.main()
                run.assert_not_called()
            self.assertFalse(output.exists())

    def test_geometry_export_rejects_prebuilt_app_before_any_simulator_work(self):
        result=subprocess.run([sys.executable,'-I','-B',str(house.ROOT/'apple/scripts/house-pilot'),
            '--export-sprites','--app','unused.app'],capture_output=True,text=True)
        self.assertEqual(result.returncode,2)
        self.assertIn('must build from current sources',result.stderr)

    def test_geometry_export_rejects_source_change_during_build(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);self.geometry_fixture(root)
            def changed_build(device,derived):
                (root/'apple/sources/world/GameWorld.swift').write_text('changed while building')
                return root/'unused.app'
            tools=SimpleNamespace(simulator=lambda:'unused-simulator',build=changed_build)
            with patch.object(bridge,'ROOT',root),patch.object(bridge.play,'playtest',return_value=tools),\
                 patch.object(sys,'argv',['house-pilot','--export-sprites','--output',str(root/'.local/export')]):
                with self.assertRaisesRegex(ValueError,'source changed during the app build'):bridge.main()

    def test_plan_only_reports_packing_estimate_without_claiming_upper_bound_or_writing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);path,_=self.geometry_fixture(root);output=root/'unused-output'
            text=io.StringIO()
            with patch.object(export.house,'ROOT',root),patch.object(sys,'argv',[
                'house-export','--layout',str(path),'--output',str(output),'--plan-only']),contextlib.redirect_stdout(text):
                export.main()
            record=json.loads(text.getvalue())
            self.assertIn('fullCanvasPackingEstimateRGBABytes',record)
            self.assertNotIn('fullCanvasRGBAUpperBound',record)
            self.assertFalse(output.exists())

    def section_fixture(self):
        def box(identity,size,position):
            return {'id':identity,'size':size,'position':position,'rotation':[0,0,0,1],
                    'colour':[.34,.32,.28],'unlit':False}
        boxes=[box('low-owner',[2,.28,.3],[0,.14,0]),box('high-owner',[2,2.52,.3],[0,1.54,0])]
        boxes += [box(name,[.18,.22,.3],[x,.11,0]) for name,x in [('edge-L',-1),('edge-R',1)]]
        boxes += [box('middle-threshold',[2,.025,.15],[0,.0125,0]),
                  {**box('bright-cue',[.09,.08,.07],[-1,.21,.18]),'unlit':True}]
        nodes=[{'id':'lower-node','spriteID':'low-owner','parent':'wall-group'},
               {'id':'higher-node','spriteID':'high-owner','parent':'wall-group'}]
        children=[{'id':b['id'],'spriteID':b['id'],'parent':'door-group',
                   'position':b['position'],'box':{'unlit':b['unlit']}} for b in boxes[2:]]
        world={'presentation':{'environment':{'nodes':nodes,'section':{'pieces':[{'node':n['id']} for n in nodes]},
            'wallTops':[{'node':'higher-node','building':True,'minimum':[-1,.28,-.15],'maximum':[1,2.8,.15],
                          'cut':{'levels':[.28]}}]},
            'stage':{'doorways':['door-group'],'nodes':children}}}
        return world,boxes

    def test_section_colour_uses_exported_owners_and_only_doorway_edges(self):
        world,boxes=self.section_fixture();value=house.section_appearance(world,boxes)
        self.assertEqual(value,{'wallBaseUpFaces':['low-owner'],'doorwayJambs':['edge-L','edge-R'],
            'cameraOnly':True,'nonCameraSurface':'principled','physicalOccludersPreserved':True})
        self.assertNotIn('middle-threshold',value['doorwayJambs'])
        self.assertNotIn('bright-cue',value['doorwayJambs'])

    def test_ambiguous_or_missing_section_base_is_rejected(self):
        for duplicate in (False,True):
            world,boxes=self.section_fixture()
            if duplicate:
                boxes.append({**boxes[0],'id':'extra-low-owner'})
                world['presentation']['environment']['nodes'].append({
                    'id':'extra-low-node','spriteID':'extra-low-owner','parent':'wall-group'})
                world['presentation']['environment']['section']['pieces'].append({'node':'extra-low-node'})
            else:boxes.pop(0)
            with self.assertRaisesRegex(ValueError,'requires one base'):
                house.section_appearance(world,boxes)

    def test_floating_headers_keep_their_real_apertures_without_a_synthetic_base(self):
        for bottom in (1.9,2.2):
            world,boxes=self.section_fixture()
            environment=world['presentation']['environment']
            environment['wallTops'][0]['minimum'][1]=bottom
            boxes[1]['size'][1]=2.8-bottom
            boxes[1]['position'][1]=(bottom+2.8)/2
            value=house.section_appearance(world,boxes)
            self.assertEqual(value['wallBaseUpFaces'],[])
            # An invented support closing the aperture must not become a cut-colour owner.
            boxes[0]['size'][1]=bottom
            boxes[0]['position'][1]=bottom/2
            with self.assertRaisesRegex(ValueError,'floating header'):
                house.section_appearance(world,boxes)


if __name__=='__main__':unittest.main()
