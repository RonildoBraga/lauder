# Authored house level

`house.blend` is the editable world source for the bounded outdoor/house prototype
([#329](https://github.com/RonildoBraga/lauder/issues/329)). It was bootstrapped once
from the proven scene. It contains real visual box meshes/materials, separate
semantic volumes/anchors, and explicit ownership links; no legacy level is restored.
The project MIT licence applies.

The current [#335 assignment](https://github.com/RonildoBraga/lauder/issues/335)
aligns cellar, ground and upper exterior walls on a shared **20 × 9 metre interior
footprint**, retaining stair openings and endpoints. Ground geometry remains the
reference. The [current report](../../../docs/reviews/candle-lighting-pilot.md)
records source/export and app evidence; earlier reports retain their own source
hashes.

## Inspect by floor

The Collections and floor presets are saved in `house.blend`. Each preset has
been reloaded independently and exported to byte-identical runtime JSON. The
[current plan](../../../docs/prototype-plan.md#verification-status) records the
remaining app/capture/review gates; earlier gameplay evidence stays source-bound.

Open `house.blend` and choose a **View Layer** from Blender's top-right dropdown:

| View Layer | Inspection scope |
| --- | --- |
| **All levels** (default) | Complete world geometry, including the roof |
| **Cellar only** | Cellar and cellar-to-ground stairs |
| **Ground only** | Ground floor and both stair connections |
| **Upper only** | Upper floor and ground-to-upper stairs |

Use **All levels** to restore the complete scene after inspecting a floor. These
are editing views, not simulations of in-game roof/wall cutaways.

In the Outliner, expand **World visual meshes**. Its Collections organise the
existing objects without changing their parent/transform hierarchy:

| Collection | Content |
| --- | --- |
| **Outdoors** | Site and outdoor geometry |
| **Cellar**, **Ground floor**, **Upper floor** | Visual geometry for each level |
| **Roof** | Roof geometry |
| **Stairs and connections** | **Cellar to ground stairs** and **Ground to upper stairs** |
| **Presentation helpers** | Runtime shrouds, cellar context and void geometry; hidden in the viewport |

The separate **Semantic markers - wire** root holds semantic helpers: collision
footprints, room/mission volumes, stair endpoints and cut planes. It is hidden in
the viewport by default; reveal it deliberately when editing those markers.
Keep stable `ld_id` values, object parents, transforms, links and render flags
intact. Use Collections/View Layers for inspection rather than deleting roofs,
reparenting objects or changing `hide_render`, which controls exported content.
The exporter reads the complete scene regardless of the active inspection preset.
In its separate headless process, it temporarily enables hidden/excluded
Collections and objects for evaluation, then restores their editor flags. Render
flags remain unchanged. Use normal Collection/View Layer editing. Saving a
changed source still requires deliberate export/provenance checks below, even
when runtime JSON is unchanged.

## Lighting preview

The [shared sunset profile](../../../docs/decisions/0032-shared-sunset-lighting.md)
uses actual key/fill SUNs in the saved **Lighting** Collection. Edit their
orientation, colour and energy, and the scene exposure; export reads those saved
properties. Saved-light export, all four floor presets and preview behaviour are
checked at their recorded sources; the plan records current app/rendered gates.
Keep the four existing floor View Layers and structural ownership unchanged.

For the current project preview, open `blender/lighting/preview.py` in Blender's
Text Editor and run it once per session, or use the MCP equivalent. Return to
the 3D Viewport; its **Lauder** tab contains the **Lauder lighting** panel.
**Exterior light control** validates the source profile and selects scene-lit Material Preview; **Solid editing** returns to
neutral Solid shading. Colour, Energy and Exposure controls edit the scene
intentionally; mode selection itself does not save, export or start play. This
session script replaces the obsolete Game Look preview and is not an
installed/autoloaded extension. Invalid/hidden SUN data refuses preview without
changing its mode. Registration preserves the MCP connection; source-file hashes
remain unchanged by registration/mode selection. App/sprite appearance and review
gates remain in the [plan](../../../docs/prototype-plan.md).

This is a **global source-light control**, not a preview of room-filtered candle
lighting. The separate Debug candle diagnostic tests that behaviour. In the
source, tagged POINT helpers under **Lighting** and the hidden workshop marker
under **Semantic markers - wire** supply the pilot data. Keep their stable IDs,
room/floor properties and doorway link intact. The marker stays hidden for
authoring; the candles stay available in every floor View Layer.

Use the [pipeline lighting contract](../../../docs/sprite-asset-pipeline.md#shared-lighting)
for direction/colour units, native calibration and affected capture requirements.
The editor preview does not establish the final Unlit sprite appearance: lighting
edits require deliberate export and fresh captures.

## Export and validate

Edit the saved source, then explicitly export in a separate background process:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/levels/house/export.py -- --publish
python3 -I -B blender/levels/house/verify.py
python3 -I -B blender/levels/house/test-level.py
```

The exporter reads actual saved objects and writes
`apple/sources/content/house-level.json` plus `manifest.json`. The same deliberate
publish also writes `apple/sources/content/candle-pilot.json` and its separate
source receipt from the tagged helpers. It never saves the
source or drives the open artist scene. Sprite captures consume this exported
level through the runtime's checked, derived geometry snapshot; they do not
introduce a second authored layout. Re-export/rebake after an intentional edit.

`World visual meshes` retains the original visual hierarchy and primitive materials.
Stable `ld_id` custom properties identify objects;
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
