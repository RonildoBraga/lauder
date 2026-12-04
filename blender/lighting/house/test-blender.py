"""Headless source/transport controls; never saves either authored document."""
from pathlib import Path
import sys
import bpy
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from source import ROOT, SOURCE, HOUSE, fingerprints, prepare

before=fingerprints()
scene,collection,physical,record=prepare()
assert set(record['sourceSUNShadows'])=={'lighting.key','lighting.fill'}
assert not any(record['sourceSUNShadows'].values())
assert record['bakeSUNShadows'] is True
assert len(record['candles'])==2 and all(c['shadow'] for c in record['candles'])
assert len(physical)==record['physicalParts'] and len(physical)>=20
assert all(not o.visible_camera and o.visible_shadow and o.visible_diffuse for o in physical.values())
assert all(o.get('ld_domain')=='environment' for o in physical.values())
assert not any(o.get('ld_runtime_id')=='environment.void' for o in physical.values())
assert all(o.type!='LIGHT' or o.data.use_shadow for o in collection.objects)
assert all(layer.exclude for layer in bpy.context.view_layer.layer_collection.children if layer.collection!=collection)
assert fingerprints()==before
print('Physical sprite bake: canonical linked geometry, two ground-floor candles, scratch SUN shadows, camera-only cutaways and unchanged sources verified')
