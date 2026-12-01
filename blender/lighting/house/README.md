# Playable house lighting

The saved `house-lighting.blend` is a lighting rig, not a second level. It links the canonical [`house.blend`](../../levels/house/house.blend) collections and owns only six shadowed candle spotlights, two per floor, with the successful dark-room calibration. Edit geometry and gameplay markers in the canonical house. No character mesh or actor animation belongs in this bake.

The producer opens the rig in a separate background Blender process. It copies physical geometry into scratch memory, generates a single shared UV atlas, and bakes candle-only diffuse indirect radiance with material colour included. The full physical shell stays present for light transport even when gameplay later hides its roof or front walls. Linked sunset and diagnostic lights are excluded; ambient world strength is zero. Direct candle light and sunset remain native runtime lights.

Generated receiver parts use the existing stable owner IDs and centred owner-local coordinates. A surface's outward-facing space determines whether it belongs to the cellar, ground, upper or outside lighting zone. Their children inherit existing floor, roof and cutaway visibility. Outside parts receive no candle indirect contribution. The separate combined physical blocker mesh preserves shadow occlusion when presentation hides walls; dynamic stage gates and presentation helpers are excluded.

The atlas is one 512 × 512 opaque RGBA16Float image: scene-linear, little endian, top-left rows and bottom-left UV coordinates, without mipmaps. It adds 2 MiB. The aggregate checked base image allocation, including retained comparison resources, is approximately 111.975 MiB of the 112 MiB bound. This deliberately limits indirect detail; validate visual quality on the phone before increasing density or complexity. Moving actors receive native direct light but are absent from static indirect radiance.

From the repository root, create the rig only when no saved rig exists:

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/create.py
```

Bake to a fresh ignored directory; `--publish` explicitly replaces generated runtime resources and the receipt after validation:

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/bake.py -- --samples 512 --output .local/house-lighting-bake --publish
python3 blender/lighting/house/validate.py
python3 blender/lighting/house/test-contract.py
```

Source-level checks also require Blender and do not save either source:

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/test-blender.py
```

The producer records exact rig, canonical house, checked world, source receipt, producer and output hashes. Portable validation rejects drift, missing box faces, UV overlap, mismatched physical blockers, invalid half floats, unsupported light counts and budget overflow. A real zero-diffuse-bounce control must be black; the ordinary indirect bake must contain positive radiance. Shared numeric, half-float encoding and Cycles bake helpers come from the retained room comparison; this pipeline does not duplicate its implementation.

These project-authored sources, tools and generated lighting data follow the repository MIT licence.
