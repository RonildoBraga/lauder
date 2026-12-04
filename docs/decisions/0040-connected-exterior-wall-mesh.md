# ADR 0040 — connected exterior-wall mesh with derived delivery pieces

**Date:** 4 December 2026. **Status:** accepted direction; implementation and review in progress. **Tracking:** [#362](https://github.com/RonildoBraga/lauder/issues/362). The [prototype plan](../prototype-plan.md#connected-exterior-wall-authoring--in-progress) owns changing verification and delivery status.

## Context

The maintainer confirmed that the house should be a continuous hollow form with real door/window holes. ADR [0036](0036-house-shell-authoring.md) generated independent boxes from numeric controls; its use of “connected shell” described aligned construction, not a connected editable mesh. This decision corrects that mismatch while preserving the single-floor scope in [0039](0039-single-floor-gameplay-slice.md) and sprite rendering in [0038](0038-sprite-only-presentation.md).

## Decision

Use one connected, manifold exterior-wall solid around a hollow interior. Door/window apertures are actual voids with reveal faces and lintels, not painted rectangles or full-height gaps. Keep the floor, roof and internal partitions separate so authors can inspect them independently and runtime visibility can retain its existing ownership.

The evaluated exterior mesh is the sole editable source for its wall shape. An explicit **Update house shell** decomposes that supported orthogonal geometry into exact boxes for the existing level exporter, sprite capture and section/cutaway contracts. Generated pieces are saved delivery data, hidden and selection-locked; nobody assembles or edits a second box layout. This does not introduce arbitrary-mesh collision, a new schema or a native-renderer fallback.

Validate the mesh's connectedness, manifold structure, apertures and bounded material assignments. Prove that the delivery pieces reproduce the source's occupied volume and supported materials, including corners and opening reveals. Update derives from the actual evaluated mesh rather than rebuilding an independent construction plan. Reject unsupported edits and stale or modified caches before export; normal export must not repair, save or rebake the source. Exact supported edits and commands belong to the [house guide](../../blender/levels/house/README.md).

Use a distinct authoring role with no sprite identity for the connected mesh. The generated cache alone owns runtime visual/sprite IDs. Its collection is hidden from viewport/render while object-level enablement flags remain unchanged for export. Headless lighting tools copy only validated delivery owners into a disposable bake scene, preventing the visible source mesh from becoming a duplicate physical caster. Include the decomposition producer in level, sprite and lighting provenance.

Window holes remain physically open for baked light. Separate camera-only seals conceal interiors while the hero is outside; they do not cast permanent shadows or close the physical apertures. Floor-level movement collision remains solid at window sills, and derives filled corners without closing door routes. Preserve selective roof/wall cutaways, existing interior membership and stable semantic roles.

## Consequences and alternatives

- Keeping the old numeric-control assembly would preserve export compatibility but not meet the requested connected authoring experience. Superseded for exterior walls.
- Joining overlapping boxes without removing internal faces would change the Outliner, not provide a connected wall solid. Rejected.
- Sending one indivisible arbitrary mesh directly to runtime would replace the proven collision, sprite-depth and cutaway contracts. Unnecessary for this bounded correction.
- A generated exact-box cache preserves those consumers while exposing one editable exterior mesh. It adds a conversion/parity boundary, so unsupported geometry must fail clearly instead of being approximated.

This simplifies authoring, not necessarily draw count, sprite allocation or thermal cost. The prototype remains one floor with the same gameplay. Refresh affected level/lighting/image outputs genuinely, preserve existing budgets and verify source mutation, owner isolation, collision and rendered routes. Independent Claude review precedes an authorised merge; phone checks and releases retain their separate go-ahead. No completed implementation or test result is established by this decision alone.
