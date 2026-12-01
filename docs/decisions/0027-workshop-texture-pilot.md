# ADR 0027 — one-room baked texture comparison

**Date:** 30 November 2026. **Status:** assigned experiment; implementation and bounded Simulator comparison verified, review requested. Not a decision to replace the live-lit environment.
**Tracking:** [issue #306](https://github.com/RonildoBraga/lauder/issues/306).

**Later scope and authoring amendment:** this workshop snapshot remains a bounded Debug control. [ADR 0030](0030-scene-sprite-presentation.md) defines the unmerged full-scene image candidate; [ADR 0031](0031-blender-level-authoring.md) assigns saved Blender level authoring instead of editable Swift geometry. The original snapshot direction and evidence below describe this pilot, not the new level-authoring contract.

## Context and scope

The maintainer assigns the one-room pilot, checking Claude's recommendations first, preserving gameplay and collisions and showing the result in Simulator. Claude proposes baked images on the existing 3D surfaces, rather than a single painted backdrop. The experiment covers the eastern workshop and its upstairs stair only. The western rooms, cellar, exterior, upper floor, doors, enemies and current hero appearance retain their existing rendering.

## Decision for the experiment

Keep `DungeonLayout` as the sole geometry/rule authority. `EnvironmentPresentation` records the boxes it actually constructs, including final names and stair rotations. A Debug-only export produces a snapshot; Blender receives that snapshot one way. There is no separately maintained Blender level and no restored bridge-era tooling.

Only surfaces within the workshop's existing wall boundary are selected. The boundary derives from the dividing wall west of the existing front entry and the existing building shell. A long floor or shell wall can span other rooms. Split its **exterior faces** for material assignment, retaining the original parent, transform, full bounds, group membership and cutaway bounds. Do not introduce internal faces at subdivision planes. The source model remains unchanged in the control; the candidate replaces its model with surface children using the same outside planes. Neither path creates colliders.

Generate fixed-density, padded face textures in a separate headless Blender process. Use the sprite recipe's key/fill directions, energies and colour settings, with deterministic modest surface detail. The generated scratch scene is saved and reloaded before rendering; the running Blender document and existing mannequin sources are untouched. The recipe, actual geometry snapshot and pixel-producing tools supply provenance. Portable validation requires no Blender; native tests compare the checked snapshot against the current constructed environment.

Use one shared opaque `UnlitMaterial` texture without additional live relighting or post-process tone mapping. Original outside pieces keep their original live-lit material. Continuous shell walls bake only their room-facing side: their exterior faces and caps retain live lighting across the entire wall, avoiding a sharp material boundary outside the pilot room. Baked/live face subsets are disjoint and retain only the original exterior planes. Every existing roof, wall, stair and floor group retains its visibility/fade owner. Do not bake shadows or AO from neighbouring, removable boxes: they would remain painted on the floor when their occluder disappears. This pilot therefore evaluates directional shading and surface texture, **not** a complete room lightmap with soft contact shadows. Shared lights do not prove colour parity between Blender, RealityKit and the hero's material colours; orthogonal face cameras also retain a small view-dependent Principled highlight difference from the hero capture.

The candidate is enabled only by the Debug `LauderHouseTextures` argument. The default and Release environment stay live-lit. The existing sprite path and camera remain unchanged; this is a rendering comparison, not a gameplay assignment or release.

## Alternatives and trade-offs

| Option | Result |
| --- | --- |
| Whole-room painted backdrop | Rejected for this pilot: depth, openings and cutaway variants require additional machinery. |
| Separate hand-authored Blender house | Rejected: creates a second layout to keep in sync. |
| Textured exterior surfaces from actual render boxes | Selected: preserves depth and ownership; adds bounded UV/resource tooling and some visual triangles. |
| Keep today's live-lit boxes | Retained as the matching control and fallback decision if quality/cost does not justify expansion. |

One atlas is bounded to **8 MiB logical RGBA**, maximum 2048 per dimension, with four-pixel extruded gutters and no mips. Density is 40 texels/metre with a four-pixel minimum for thin faces. Analytic faces extend two texels outside the capture frame to avoid TAA coverage at box edges; physical sample positions remain fixed and no content resampling or alpha repair is used. This budget is additional to the hero's unchanged 32 MiB cap. Report actual loaded format, dimensions and mip count. PNG size and logical texel bytes do not establish GPU allocation/residency, phone rendering savings or a sustained frame-rate result.

## Verification and next gate

- Compare actual live/baked Simulator captures at identical camera, hero pose, scale and room positions: workshop, entry, stair foot, mid-ramp, upstairs and cellar.
- Check subdivision coverage, original bounds/planes, parent/group retention, cutaway opacity, stale layout rejection and texture integrity with native/portable checks.
- Run ordinary input-driven sprite routes with the candidate, including stairs, pursuit, defence and shortcut/Retry. Static views do not establish traversal.
- Preserve pure gameplay/collision source files byte for byte and run the complete standard check.
- Request Claude's independent review on the prepared PR. Posting the request is not a completed review.

The maintainer reviews the visual result before wider adoption. Mobile residency/performance, colour calibration (#304), richer environment art, new rooms, merge and another TestFlight upload are separate decisions.
