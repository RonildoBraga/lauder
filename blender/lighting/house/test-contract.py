#!/usr/bin/env python3
"""Offline field extent, floor/wall masking and malformed-payload regressions."""
import copy
import unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from contract import validate, floor_colours_from_png


class FieldTests(unittest.TestCase):
    def fixture(self):
        world={'layout':{'buildingBounds':[0,0,1,1], 'levels':[
            {'id':level,'floors':[[0,0,1,1]],'walls':[]} for level in [-1,0,1]]}}
        data={'version':1,'minimum':.22,'outsideColour':[1,.8,.6],'floors':[
            {'level':level,'origin':[.25,.25],'cellSize':.5,'width':2,'height':2,
             'colours':[[.4,.3,.2] for _ in range(4)],'valid':[True]*4} for level in [-1,0,1]]}
        return data,world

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
