# ADR 0036 — control-driven full-house shell

**Date:** 2 December 2026. **Status:** assigned implementation; independent review pending. **Tracking:** [#337](https://github.com/RonildoBraga/lauder/issues/337). The [plan](../prototype-plan.md) owns verification and merge gates.

## Context

The maintainer assigned applying the simpler room-shell authoring approach to the full house, preserving the aligned floors, stairs and selective wall/roof cutaways. The previous house uses individually authored box meshes. The room comparison already demonstrates explicit controls generating independently visible pieces. The full-house migration must preserve the current playable layout before supporting deliberate edits.

## Decision

Use a small, house-specific set of authoring controls and an explicit **Update shell** operation. Generate the house's structural pieces beneath their existing stable owners. Retain the common footprint, three floor elevations, stair holes/endpoints, object identities, materials, floor views and runtime section graph. Do not replace them with one indivisible runtime mesh or introduce a new world schema, collider, navigation system or Swift renderer.

Controls are the editable construction source. Generated box meshes remain saved Blender objects, selection-locked against accidental editing; linked semantic markers retain their ownership and are validated alongside them. Export reads those objects and refuses stale controls or altered generated output. Updating never automatically saves, exports or rebakes; it validates the complete proposed change before applying it. The current footprint and stair topology remain bounded references rather than a claim of arbitrary building editing.

Supported opening edits must update the corresponding wall runs, frames, collision/portal bounds and visibility metadata together. Unsupported structural changes fail clearly instead of leaving inconsistent geometry and rules. Exact supported controls and commands belong in the [house guide](../../blender/levels/house/README.md), rather than a second editable layout in this record.

## Alternatives and consequences

- Joining all walls, floors and roofs into one mesh reduces objects but breaks selective visibility ownership. Rejected.
- Keeping manually placed pieces preserves the engine contract but retains the assembly problem. Superseded for managed house structure.
- A general procedural world editor introduces unrelated topology and navigation work. Not assigned.
- Explicit controls generating the existing section graph simplify assembly while reusing the proven exporter, physics and cutaway rules. Selected.

This is a migration of authoring responsibility, not a new map or art pass. Baseline runtime JSON parity is the first gate. Scratch tests must prove real generation, supported edit/update/revert, invalid-edit atomicity, actual opening/slab coverage and floor-view independence. Source changes require genuine affected image and indirect-light captures, even if resulting pixels remain identical. Existing budgets and provenance checks remain in force.

Runtime object counts and draw cost are unchanged. The simplification removes manual structural assembly rather than claiming a rendering optimisation. Regeneration retains stable names, parents, materials and bounded source Float32 precision corrections; desired dimensions come from the controls and construction plan, not a saved copy of the old exported world.

## Verification and review

The [migration report](../reviews/house-shell-authoring.md) records actual baseline comparison, source controls, dependent captures and rendered tests. Standard checks consume checked exports without Blender; source mutation tests additionally require the installed Blender executable and independent scratch copies. Preserve the live unsaved artist document.

Request Claude's independent review of source authority, generated/semantic consistency, edit boundaries and preservation of stairs/cutaways on the prepared PR. A posted request does not imply review. This assignment authorises implementation and review preparation, not merge or deployment.
