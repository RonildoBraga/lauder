#!/usr/bin/env python3
"""Offline field extent, floor/wall masking and malformed-payload regressions."""
import copy
import struct
import unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from contract import validate, floor_colours_from_png, render_settings, validate_render


class FieldTests(unittest.TestCase):
    def fixture(self):
        world={'layout':{'buildingBounds':[0,0,1,1], 'levels':[
            {'id':level,'floors':[[0,0,1,1]],'walls':[]} for level in [-1,0,1]]}}
        data={'version':1,'minimum':.22,'outsideColour':[1,.8,.6],'floors':[
            {'level':level,'origin':[.25,.25],'cellSize':.5,'width':2,'height':2,
             'colours':[[.4,.3,.2] for _ in range(4)],'valid':[True]*4} for level in [-1,0,1]]}
        return data,world

    def grid_fixture(self,width=2,height=2,origin=(.25,.25)):
        cell=.5
        bounds=[origin[0]-cell/2,origin[1]-cell/2,
                origin[0]-cell/2+width*cell,origin[1]-cell/2+height*cell]
        world={'layout':{'buildingBounds':bounds,'levels':[
            {'id':level,'floors':[bounds.copy()],'walls':[]} for level in [-1,0,1]]}}
        data={'version':1,'minimum':.22,'outsideColour':[1,.8,.6],'floors':[
            {'level':level,'origin':list(origin),'cellSize':cell,'width':width,'height':height,
             'colours':[[.4,.3,.2] for _ in range(width*height)],'valid':[True]*(width*height)}
            for level in [-1,0,1]]}
        return data,world

    def actual_render(self):
        render=render_settings()
        record={key:render[key] for key in
                ('engine','samples','viewTransform','look','displayDevice','exposure','gamma')}
        for key in ('exposure','gamma'):
            record[key]=struct.unpack('>f',struct.pack('>f',render[key]))[0]
        return record,render

    def test_actual_colour_management_matches_resolved_recipe_binary32(self):
        record,render=self.actual_render()
        self.assertEqual(record['exposure'],struct.unpack('>f',struct.pack('>f',.63))[0])
        validate_render(record,render)

    def test_wrong_saved_or_adjacent_exposure_is_rejected(self):
        record,render=self.actual_render()
        bits=struct.unpack('>I',struct.pack('>f',record['exposure']))[0]
        adjacent=struct.unpack('>f',struct.pack('>I',bits+1))[0]
        for exposure in (1.0,.63,adjacent,float('nan'),True):
            changed=copy.deepcopy(record);changed['exposure']=exposure
            with self.subTest(exposure=exposure),self.assertRaisesRegex(ValueError,'actual exposure'):
                validate_render(changed,render)

    def test_wrong_or_missing_capture_colour_management_is_rejected(self):
        record,render=self.actual_render()
        for key,wrong in [('viewTransform','Standard'),('look','None'),('displayDevice','Display P3'),
                          ('gamma',1.01),('samples',32),('engine','BLENDER_EEVEE_NEXT')]:
            for value in (wrong,None):
                changed=copy.deepcopy(record);changed[key]=value
                with self.subTest(key=key,value=value),self.assertRaises(ValueError):
                    validate_render(changed,render)

    def test_runtime_grid_dimensions_are_enforced_before_publication(self):
        for width,height in [(1,2),(2,1),(129,2),(2,129),(128,79)]:
            data,world=self.grid_fixture(width,height)
            with self.subTest(width=width,height=height),self.assertRaisesRegex(ValueError,'field allocation'):
                validate(data,world)
        for width,height in [(128,2),(2,128),(128,78)]:
            data,world=self.grid_fixture(width,height)
            self.assertEqual(validate(data,world)['cells'],3*width*height)

    def test_runtime_origin_bounds_have_matching_canonical_extent(self):
        for origin in [(100,-100),(-100,100)]:
            data,world=self.grid_fixture(origin=origin)
            validate(data,world)
        for origin in [(100.0001,0),(0,-100.0001)]:
            data,world=self.grid_fixture(origin=origin)
            with self.subTest(origin=origin),self.assertRaisesRegex(ValueError,'sample coordinates'):
                validate(data,world)

    def test_png_rows_become_increasing_world_z_without_reversing_x(self):
        # Two distinct X samples on each of three asymmetric PNG rows (high Z first).
        pixels=bytes([10,11,12,255, 20,21,22,255,
                      30,31,32,255, 40,41,42,255,
                      50,51,52,255, 60,61,62,255])
        expected=[[round(value/255,6) for value in colour]
                  for colour in ([50,51,52],[60,61,62],[30,31,32],[40,41,42],[10,11,12],[20,21,22])]
        self.assertEqual(floor_colours_from_png(2,3,pixels),expected)
        self.assertEqual(floor_colours_from_png(2,1,pixels[:8]),expected[-2:])

    def test_png_conversion_rejects_malformed_sample_dimensions(self):
        for width,height,pixels in [(2,3,b'\0'*20),(True,1,b'\0'*4),(0,1,b''),(1,-1,b'')]:
            with self.assertRaises(ValueError):floor_colours_from_png(width,height,pixels)

    def test_complete_three_floor_field(self):
        data,world=self.fixture();self.assertEqual(validate(data,world),{'floors':3,'cells':12})

    def test_missing_duplicate_or_reordered_floor_rejected(self):
        for levels in [[0,1],[-1,0,0],[1,0,-1]]:
            data,world=self.fixture();data['floors']=[next(f for f in data['floors'] if f['level']==i) for i in levels]
            with self.assertRaises(ValueError):validate(data,world)

    def test_nonfinite_unbounded_and_wrong_channel_payloads_rejected(self):
        for colour in [[float('nan'),0,0],[1.01,0,0],[-.01,0,0],[1,1],[True,0,0]]:
            data,world=self.fixture();data['floors'][0]['colours'][0]=colour
            with self.subTest(colour=colour),self.assertRaises(ValueError):validate(data,world)

    def test_sample_count_and_allocation_are_bounded(self):
        changes=[lambda f:f.update(width=10001),lambda f:f['colours'].pop(),lambda f:f['valid'].pop(),
                 lambda f:f.update(cellSize=0),lambda f:f.update(origin=[0,0]),lambda f:f.update(width=True)]
        for change in changes:
            data,world=self.fixture();change(data['floors'][0])
            with self.assertRaises(ValueError):validate(data,world)

    def test_floor_hole_masks_actor_samples(self):
        data,world=self.fixture();world['layout']['levels'][0]['floors']=[[0,0,1,.5]]
        data['floors'][0]['valid']=[True,True,False,False]
        validate(data,world)
        data['floors'][0]['valid'][2]=True
        with self.assertRaises(ValueError):validate(data,world)

    def test_wall_cells_are_not_valid_interpolation_corners(self):
        data,world=self.fixture();world['layout']['levels'][1]['walls']=[{'bounds':[0,0,.5,1]}]
        data['floors'][1]['valid']=[False,True,False,True]
        validate(data,world)
        data['floors'][1]['valid'][0]=True
        with self.assertRaises(ValueError):validate(data,world)

    def test_unlit_or_black_floor_is_not_a_successful_candle_bake(self):
        data,world=self.fixture();data['floors'][0]['colours']=[[0,0,0]]*4
        with self.assertRaises(ValueError):validate(data,world)

    def test_invalid_minimum_cannot_hide_missing_readability(self):
        for value in [float('inf'),-1,1.01,True]:
            data,world=self.fixture();data['minimum']=value
            with self.assertRaises(ValueError):validate(data,world)


if __name__=='__main__':unittest.main()
