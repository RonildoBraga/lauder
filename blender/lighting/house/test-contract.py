#!/usr/bin/env python3
"""Mutation tests for house-owner binding, physical occluders and linear GI data."""
import copy
import json
import struct
import sys
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import contract


class HouseLightingContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.value = json.loads((contract.ROOT/contract.OUTPUT).read_text())
        cls.data = (contract.ROOT/contract.TEXTURE).read_bytes()
        cls.world = json.loads((contract.ROOT/contract.WORLD).read_text())
        cls.world_hash = contract.sha(contract.ROOT/contract.WORLD)

    def reject(self, change, message):
        value = copy.deepcopy(self.value)
        change(value)
        with self.assertRaisesRegex(ValueError, message):
            contract.validate(value, self.data, self.world, self.world_hash)

    def test_current_complete_resource(self):
        stats = contract.validate(self.value, self.data, self.world, self.world_hash)
        self.assertGreater(stats['nonblackPixels'], 100)

    def test_resource_is_bound_to_exact_world(self):
        self.reject(lambda v: v.update(worldSHA256='0'*64), 'stale world')

    def test_missing_owner_surface(self):
        self.reject(lambda v: v['parts'].pop(), 'incomplete box-owner')

    def test_duplicated_owner_part(self):
        self.reject(lambda v: v['parts'].append(v['parts'][0]), 'duplicate owner')

    def test_world_coordinates_cannot_be_applied_twice(self):
        def change(v):
            for position in v['parts'][0]['positions']:
                position[0] += 100
        self.reject(change, 'original box')

    def test_inverted_face(self):
        self.reject(lambda v: v['parts'][0]['indices'].__setitem__(slice(0, 3), [0, 2, 1]), 'winding')

    def test_duplicate_face_cannot_replace_another(self):
        def change(v):
            p = next(p for p in v['parts'] if len(p['indices']) >= 6)
            p['indices'][3:6] = p['indices'][0:3]
        self.reject(change, 'face area|overlapping global UV|blocker geometry')

    def test_stage_gates_cannot_be_permanent_occluders(self):
        def change(v):
            next(p for p in v['parts'] if p['ownerScope'] == 'stage')['physical'] = True
        self.reject(change, 'dynamic stage')

    def test_missing_roof_blocker(self):
        self.reject(lambda v: v['blockers']['indices'].__delitem__(slice(-3, None)), 'blocker geometry')

    def test_outside_has_no_candle_indirect(self):
        def change(v):
            next(p for p in v['parts'] if p['zone'] == 'outside')['indirect'] = True
        self.reject(change, 'lighting ownership')

    def test_global_uv_collision(self):
        def change(v):
            p = next(p for p in v['parts'] if p['indirect'] and len(p['indices']) >= 6)
            a, b = p['indices'][:3], p['indices'][3:6]
            for dest, source in zip(b, a):
                p['uvs'][dest] = p['uvs'][source]
        self.reject(change, 'overlapping global UV')

    def test_changed_authored_colour(self):
        self.reject(lambda v: v['parts'][0].update(colour=[1, 0, 1]), 'authored material')

    def test_two_shadowed_lights_per_floor(self):
        self.reject(lambda v: v['lights'][0].update(zone='ground'), 'two lights per floor')

    def test_atlas_hash_mismatch(self):
        self.reject(lambda v: v['atlas'].update(sha256='0'*64), 'stale atlas')

    def test_nonfinite_half_float_cannot_reach_gpu(self):
        data = bytearray(self.data)
        data[0:2] = struct.pack('<e', float('inf'))
        value = copy.deepcopy(self.value)
        value['atlas']['sha256'] = contract.digest(data)
        with self.assertRaisesRegex(ValueError, 'invalid linear pixel'):
            contract.validate(value, data, self.world, self.world_hash)

    def test_current_source_and_producer_receipt(self):
        contract.verify()

    def test_additional_atlas_cannot_exceed_shared_budget(self):
        with patch.object(contract.numeric, 'allocation', return_value={
                'combinedBaseBytes': contract.numeric.MAXIMUM_BASE_BYTES}):
            with self.assertRaisesRegex(ValueError, '112 MiB'):
                contract.allocation()

    def test_modified_receipt_is_rejected(self):
        with tempfile.TemporaryDirectory(prefix='lauder-house-contract-') as path:
            path = Path(path)
            for name in (contract.OUTPUT, contract.TEXTURE, contract.RECEIPT):
                (path/Path(name).name).write_bytes((contract.ROOT/name).read_bytes())
            manifest = path/Path(contract.RECEIPT).name
            record = json.loads(manifest.read_text())
            record['controls']['zeroBounceSettings']['direct'] = True
            manifest.write_bytes(contract.canonical(record))
            with self.assertRaisesRegex(ValueError, 'zero-bounce'):
                contract.verify(directory=path)


if __name__ == '__main__':
    unittest.main()
