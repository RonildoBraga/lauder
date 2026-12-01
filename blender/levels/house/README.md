# Authored house level

`house.blend` is the editable world source for the bounded outdoor/house prototype
([#329](https://github.com/RonildoBraga/lauder/issues/329)). It was bootstrapped once
from the proven scene. It contains real visual box meshes/materials, separate
semantic volumes/anchors, and explicit ownership links; no legacy level is restored.
The project MIT licence applies.

Edit the saved source, then explicitly export in a separate background process:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/levels/house/export.py -- --publish
python3 -I -B blender/levels/house/verify.py
python3 -I -B blender/levels/house/test-level.py
```

The exporter reads actual saved objects and writes
`apple/sources/content/house-level.json` plus `manifest.json`. It never saves the
source or drives the open artist scene. Sprite captures consume this exported
level through the runtime's checked, derived geometry snapshot; they do not
introduce a second authored layout. Re-export/rebake after an intentional edit.

`World visual meshes` holds the original visual hierarchy and primitive materials.
`Semantic markers - wire` holds collision footprints, room/mission bounds, stair
endpoints/widths and cut planes. Stable `ld_id` custom properties identify objects;
roles, names, links and list order remain explicit metadata. Scene `ld_structure`
contains only that structure and references to actual geometry objects, never an
unchanged coordinate copy. Shared `owner.wall.*` parents move the collision marker,
base and top together and are flattened out of the exported runtime hierarchy.

Coordinates are metres: runtime `(x,y,z) = (-BlenderX, BlenderZ, BlenderY)`.
Spatial values export on a micrometre grid; quaternion/material channels retain
Float32 precision. Supported visual geometry is an exact closed box, including
rotated roof/ramp boxes. Apply positive unit scale; shear, reflected transforms,
arbitrary meshes and textured/translucent material graphs are rejected. Collision
and room footprints stay axis-aligned; stairs remain Z-aligned and meet their
declared ground/upper/cellar levels. Primitive RGB, roughness and metallic come
from the actual shader. Unlit primitives use an explicit emission shader.

Run the independent saved-source controls after source/exporter changes:

```sh
python3 -I -B blender/levels/house/test-blender.py
```

They use scratch copies to prove a saved wall-owner move changes both visual and
collision exports, a material edit changes RGB, and invalid IDs/geometry/links are
rejected. The canonical source hash must remain unchanged. This is export evidence,
not a rendered gameplay, device-performance or release result.

`build.py` is the guarded migration utility, not the normal authoring command. It
refuses to overwrite an existing source. Its private bootstrap is not a runtime
dependency or a maintained Swift-coordinate fallback. Preserve the authored
source, checked JSON and matching receipt together; the `.blend` is not bundled.
