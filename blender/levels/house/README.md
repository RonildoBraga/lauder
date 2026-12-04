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

Walls, slab and roof remain independently owned meshes because gameplay cutaways
must hide selected pieces while leaving solid collision and sealed exterior
interiors. One complete ground slab fills the former stair opening. Four outdoor
patches surround it without overlaps. Simple connected-shell controls keep shared
wall and doorway coordinates consistent; this is not one joined decorative mesh.

Open `edit.py` in Blender's Text Editor and run it once per session. The **Lauder →
House shell** panel exposes **Internal partition height** (0.8–2.8 m) and **Hall
opening width** (1.2–3.5 m). Change a property, then press **Update house shell** in
Object Mode. The explicit, undoable update changes linked collision and cutaway
markers together; it never saves, exports, bakes or starts play. Direct generated
mesh edits, changed fixed references or stale controls are rejected. Footprint and
new openings require a separately assigned generator change. Props and lights
retain their ordinary source authoring paths.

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

Runtime coordinates in metres are `(x,y,z) = (-BlenderX, BlenderZ, BlenderY)`.
Spatial export uses a micrometre grid; rotations/materials retain Float32 precision.
Supported visual primitives are exact closed boxes with positive unit scale,
explicit opaque primitive materials and no shear. Collision/room footprints remain
axis-aligned. Shell owner parents are flattened from runtime hierarchy. The schema
can validate explicitly linked storeys/stairs in isolated fixtures; the current
saved house exports only ground floor and zero stairs.

`build.py` is a guarded bootstrap utility, never a production fallback. Normal work
uses the saved source. Refresh affected field/captures after intentional changes,
following the [sprite pipeline](../../../docs/sprite-asset-pipeline.md). Current
review and verification gates belong in the [plan](../../../docs/prototype-plan.md).
