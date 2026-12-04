# Authored single-floor house

`house.blend` is the editable world source for the bounded outdoor/house prototype.
The maintainer's simplification in [#360](https://github.com/RonildoBraga/lauder/issues/360)
retains the **20 × 9 metre** ground-floor interior, courtyard, rooms, two sentries
and rear service door. There is no upper floor, cellar, stair or floor opening.
The roof is directly above the ground-floor walls. The project MIT licence applies.

## Authoring and inspection

The saved **Ground floor** View Layer contains the complete house. In **World
visual meshes**, Collections separate **Outdoors**, **Ground floor**, **Roof** and
hidden **Presentation helpers**. The hidden **Semantic markers - wire** root owns
collision, interior, mission and cutaway markers. **House controls** is authoring-only.
Collection visibility is for editing; the exporter reads complete geometry and
restores editor flags. Do not use `hide_render` or deletion as an inspection preset.

**House | connected exterior walls** (`authoring.house.exterior-shell`) is the sole
editable exterior-wall volume: one welded, closed, manifold mesh surrounding the
hollow interior, with two doorway holes, lintels and two north-facing windows.
The interior measures 20 × 9 metres; exterior walls are 0.3 m thick and 2.8 m tall.
The two existing doors retain 2.2 m clearance. The windows occupy runtime
X = −16…−14.5 m and −4…−2.5 m, with sill/head heights of 1.1/1.9 m. They admit
baked light but remain blocked for movement. Floors, roof, internal partitions
and props keep their independent authoring owners. One complete ground slab and
four nonoverlapping outdoor patches provide the walking surface.

The hidden **Exterior shell - generated delivery** Collection holds locked exact
boxes derived from the actual evaluated wall surface, not another editable wall
layout. The source mesh is visible and renderable but has a nonvisual runtime
role; the delivery Collection is hidden in both viewport and ordinary renders.
Export/capture intentionally read those boxes into their own delivery context.
The game retains small independent render/cutaway owners, including floating
window headers and door lintels, while Blender exposes one continuous wall mesh.

Open `edit.py` in Blender's Text Editor and run it once per session. The **Lauder →
House shell** panel exposes **Internal partition height** (0.8–2.8 m) and **Hall
opening width** (1.2–3.5 m). Change a property, then press **Update house shell** in
Object Mode. The explicit, undoable update changes linked collision and cutaway
markers together; it never saves, exports, bakes or starts play.

For exterior changes, edit the connected mesh itself, finish Edit Mode, then press
the same **Update house shell** button. The bounded pilot supports orthogonal
faces and edges, the fixed footprint/height/thickness and both existing door
shapes. Its two rectangular north windows may be resized to 0.5–3 m wide, with
sills at least 0.9 m and heads at most 2.3 m. Preserve the two shared primitive
material slots and base/upper face assignments at the 0.28 m cut height. Changing
their colours updates the same materials used by delivery boxes. Larger topology,
material-layout or footprint changes require a deliberate contract migration.
Faces must retain the split at that material boundary; dissolving the seam would
make the source surface disagree with the two delivered material regions.

`wall_shell.py` classifies occupied grid cells from evaluated mesh intersections
and merges neighbouring columns with matching solid-height profiles. It checks
connectivity, closed winding, volume, real apertures and the fixed collision
projection before replacing generated boxes, cutaway references and window seals.
Export rejects stale source/producer receipts and edited delivery geometry,
identity or materials; it never silently repairs them. Camera-only window seals
live in **Presentation helpers**, separate from physical geometry and navigation.
The authored wall and generated boxes, cut markers and window helpers use static,
flat surfaces: no shape keys, modifiers, constraints, Object-linked material
overrides, smooth faces or custom split normals. Delivery faces retain their
single material slot. These restrictions keep displayed, baked and exported
surfaces consistent; raw mesh parity alone cannot detect evaluated deformation
or object-level shading overrides.
Props and lights retain their ordinary source authoring paths.

Preserve stable `ld_id`/sprite identities, parents, transforms and ownership.
Do not edit the same saved source concurrently with another agent or replace the
open artist document while testing. Earlier multistorey geometry remains in Git
history; it is not a current scene requirement.

## Mission markers and lighting

Package and medicine are separate ground-floor markers, at runtime **(-15.5, 0)**
and **(-8, -5.5)**. The optional shortcut control is **(-8, -5)**. Their semantic
positions/areas export through checked references, with explicit ground-floor
ownership. Swift owns one-use healing, pickup, shortcut and Retry rules. The
[walkthrough](../../../docs/gameplay-script.md) owns the intended route.

The **Lighting** Collection retains saved sunset key/fill SUNs. Use
`blender/lighting/preview.py` for scene-lit Material Preview or neutral Solid
editing; mode selection never saves or exports. Production candle placement belongs
to the [linked two-candle rig](../../lighting/house/README.md). Fresh baked images
and the actor tint field preserve physical roof/wall light blocking independently
of gameplay cutaways. The editor preview is not final Unlit sprite acceptance.

## Export and validation

Run from the repository root with the installed Blender executable:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/levels/house/export.py -- --publish
python3 -I -B blender/levels/house/verify.py
python3 -I -B blender/levels/house/test-level.py
python3 -I -B blender/levels/house/test-blender.py
python3 -I -B blender/levels/house/test-shell.py
```

Export consumes actual saved objects and writes `apple/sources/content/house-level.json`
with `manifest.json`; it never repairs stale geometry or saves the source. The
source structure stores references, not a duplicate editable layout. Saved-source
and shell tests use disposable copies, verify real mesh coverage, opening clearance,
identity/section ownership, atomic rejection and edit/revert, and leave sources unchanged.
Independent saved-source tests also check manifold connectivity and oblique-ray
occupancy against the delivered box union, preserving doorway/window voids and
full-thickness corners. A vertex-level window edit, explicit update and exact
revert establish that the source mesh drives delivery.

Runtime coordinates in metres are `(x,y,z) = (-BlenderX, BlenderZ, BlenderY)`.
Spatial export uses a micrometre grid; rotations/materials retain Float32 precision.
Delivered visual primitives are exact closed boxes with positive unit scale,
explicit opaque primitive materials and no shear. The authored connected wall is
validated separately before decomposition. Collision/room footprints remain
axis-aligned. Shell owner parents are flattened from runtime hierarchy. The schema
can validate explicitly linked storeys/stairs in isolated fixtures; the current
saved house exports only ground floor and zero stairs.

`build.py` is a guarded bootstrap utility, never a production fallback. Normal work
uses the saved source. Refresh affected field/captures after intentional changes,
following the [sprite pipeline](../../../docs/sprite-asset-pipeline.md). Current
review and verification gates belong in the [plan](../../../docs/prototype-plan.md).
