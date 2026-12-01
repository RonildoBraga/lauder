#!/usr/bin/env python3
"""Portable lighting export mutation tests; no Blender or Apple tools required."""
import copy
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("room_bake_contract", Path(__file__).with_name("validate.py"))
contract = importlib.util.module_from_spec(spec)
spec.loader.exec_module(contract)


class BakeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Deliberately HDR: the raw path must preserve values above display white.
        cls.data = struct.pack("<4e", 2.0, .5, .25, 1) * (contract.SIZE ** 2)

    def value(self):
        return {"version": 1, "id": "room-lighting-comparison",
                "camera": {"target": [0, .8, 0], "span": 9, "pitch": 35, "yaw": 45, "nativeExposure": 2},
                "actor": {"position": [0, 0, 0], "direction": 4},
                "meshes": [{"id": "floor", "positions": [[0, 0, 0], [1, 0, 0], [0, 0, 1]],
                            "normals": [[0, 1, 0]] * 3, "uvs": [[0, 0], [1, 0], [0, 1]],
                            "indices": [0, 1, 2], "colour": [.5, .5, .5],
                            "roughness": .8, "metallic": 0, "visible": True}],
                "lights": [{"id": "hearth", "type": "spot", "position": [0, 2, 0], "target": [0, 0, 0],
                            "colour": [1, .5, .2], "intensity": 1200, "radius": 7,
                            "innerAngleDegrees": 60, "outerAngleDegrees": 100, "blenderEnergyWatts": 20,
                            "shadow": {"enabled": True, "lightSize": .08}}],
                "indirect": {"file": Path(contract.TEXTURE).name, "size": [512, 512], "format": "rgba16Float",
                             "origin": "top-left", "uvOrigin": "bottom-left", "colourSpace": "scene-linear",
                             "radianceBakedColorIncluded": True, "bytes": contract.BYTE_COUNT,
                             "sha256": contract.digest(self.data)}}

    def test_valid_hdr_stays_linear_and_opaque(self):
        statistics = contract.validate(self.value(), self.data)
        self.assertEqual(statistics["maximum"], 2)
        self.assertEqual(statistics["mean"], [2, .5, .25])

    def test_atlas_payload_rejects_truncation_nan_negative_and_alpha(self):
        for data in (self.data[:-1], struct.pack("<4e", float("nan"), 0, 0, 1) + self.data[8:],
                     struct.pack("<4e", -.1, 0, 0, 1) + self.data[8:],
                     struct.pack("<4e", 0, 0, 0, 0) + self.data[8:]):
            with self.subTest(first=data[:8]), self.assertRaises(ValueError):
                contract.pixels(data)

    def test_geometry_and_light_mutations_fail(self):
        mutations = [lambda v: v["meshes"][0].update(indices=[0, 1, 3]),
                     lambda v: v["meshes"][0].update(normals=[[0, 0, 0]] * 3),
                     lambda v: v["meshes"][0].update(uvs=[[0, 0], [0, 0], [1, 1]]),
                     lambda v: v["meshes"][0].update(uvs=[[0, 0], [2, 0], [0, 1]]),
                     lambda v: v["meshes"].append({**copy.deepcopy(v["meshes"][0]), "id": "overlap"}),
                     lambda v: v["lights"][0].pop("shadow"),
                     lambda v: v["lights"][0].update(target=[0, 2, 0]),
                     lambda v: v["actor"].update(direction=8),
                     lambda v: v["camera"].update(nativeExposure=float("nan")),
                     lambda v: v["camera"].update(nativeExposure=4.01),
                     lambda v: v["lights"][0].update(intensity=40001),
                     lambda v: v["indirect"].update(radianceBakedColorIncluded=False),
                     lambda v: v["indirect"].update(sha256="0" * 64)]
        for mutate in mutations:
            value = self.value()
            mutate(value)
            with self.subTest(mutate=mutate), self.assertRaises(ValueError):
                contract.validate(value, self.data)

    def test_indirect_allocation_cannot_bypass_the_existing_texture_bound(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            counts = [contract.MAXIMUM_BASE_BYTES - contract.BYTE_COUNT - 3, 1, 1, 1]
            for name, count in zip(contract.IMAGE_MANIFESTS, counts):
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps({"rgba8BaseBytes": count}))
            self.assertEqual(contract.allocation(root)["combinedBaseBytes"], contract.MAXIMUM_BASE_BYTES)
            path.write_text(json.dumps({"rgba8BaseBytes": 2}))
            with self.assertRaisesRegex(ValueError, "aggregate comparison"):
                contract.allocation(root)

    def test_saved_actor_reference_cannot_be_relabelled_with_a_changed_atlas(self):
        saved = contract.digest(b"actor atlas used to construct the saved source")
        inputs = {contract.INPUTS[0]: saved}
        contract.validate_actor_source(saved, inputs)
        for stamp, current in ((None, saved), (saved, contract.digest(b"new actor pose"))):
            with self.subTest(stamp=stamp), self.assertRaisesRegex(ValueError, "reference actor source is stale"):
                contract.validate_actor_source(stamp, {contract.INPUTS[0]: current})

    def test_receipt_requires_actual_gi_flags_source_and_producer(self):
        with tempfile.TemporaryDirectory() as folder:
            root, output = Path(folder), Path(folder) / "fresh"
            output.mkdir()
            for name in [contract.SOURCE, *contract.TOOLS]:
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(name.encode())
            for name in contract.IMAGE_MANIFESTS:
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps({"rgba8BaseBytes": 128}))
            value = self.value()
            resource = output / Path(contract.OUTPUT).name
            resource.write_bytes(contract.canonical(value))
            texture = output / Path(contract.TEXTURE).name
            texture.write_bytes(self.data)
            record = {"version": 1, "source": contract.SOURCE, "sourceSHA256": contract.sha(root / contract.SOURCE),
                      "sourceUnchanged": True, "tools": {name: contract.sha(root / name) for name in contract.TOOLS},
                      "inputs": {name: contract.sha(root / name) for name in contract.INPUTS},
                      "allocation": contract.allocation(root),
                      "outputs": {contract.OUTPUT: contract.sha(resource), contract.TEXTURE: contract.sha(texture)},
                      "bake": {"engine": "CYCLES", "version": "5", "type": "DIFFUSE", "direct": False,
                               "indirect": True, "colour": True, "diffuseBounces": 4, "maxBounces": 8,
                               "samples": 64, "adaptiveSampling": False, "margin": 4,
                               "actorsExcludedFromBake": True, "sceneLinearPixels": True,
                               "imageColourSpace": "Linear Rec.709"},
                      "controls": {"indirect": contract.pixels(self.data), "zeroBounce": {"maximum": 0},
                                   "zeroBounceSettings": {"diffuseBounces": 0, "maxBounces": 0,
                                                          "direct": False, "indirect": True, "colour": True},
                                   "maximumDifference": 2}}
            receipt = output / Path(contract.RECEIPT).name
            receipt.write_bytes(contract.canonical(record))
            contract.verify(root, output)
            for mutate in (lambda r: r["bake"].update(direct=True),
                           lambda r: r["bake"].update(indirect=False),
                           lambda r: r["bake"].update(diffuseBounces=0),
                           lambda r: r["bake"].update(adaptiveSampling=True),
                           lambda r: r["controls"]["zeroBounce"].update(maximum=.01),
                           lambda r: r.update(sourceSHA256="0" * 64),
                           lambda r: r["tools"].update({contract.TOOLS[0]: "0" * 64})):
                changed = copy.deepcopy(record)
                mutate(changed)
                receipt.write_bytes(contract.canonical(changed))
                with self.subTest(mutate=mutate), self.assertRaises(ValueError):
                    contract.verify(root, output)


if __name__ == "__main__":
    unittest.main()
