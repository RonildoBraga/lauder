# ADR 0031 — Blender-authored level content

**Date:** 1 December 2026. **Status:** implemented; [source, native and rendered Simulator checks pass](../reviews/blender-world-authoring.md). Independent review remains pending. **Tracking:** [#329](https://github.com/RonildoBraga/lauder/issues/329) / [PR #331](https://github.com/RonildoBraga/lauder/pull/331). This is an unmerged candidate, not a release. The [current plan](../prototype-plan.md) owns live status.

## Context and authority

The maintainer authorises making Blender the source for the house level and updating/simplifying the relevant documentation. The existing scene-sprite candidate is tracked in [#327](https://github.com/RonildoBraga/lauder/issues/327) / [PR #328](https://github.com/RonildoBraga/lauder/pull/328); it remains an unmerged dependency. The first migration must preserve the current house and gameplay rather than combine an authoring change with another design experiment.

[ADR 0023](0023-basic-rig-dungeon-prototype.md) deliberately used a Swift layout literal to test one disposable route. [ADR 0024](0024-outdoor-house-prototype.md) extended that contract to the house. The later [workshop](0027-workshop-texture-pilot.md) and [scene-sprite](0030-scene-sprite-presentation.md) captures consumed constructed scene geometry one way. Those choices proved the content contract but make further authoring awkward. Keeping another independently edited Blender layout would create drift.

## Decision

Use `blender/levels/house/house.blend` as the single editable level source. A focused exporter writes the validated runtime `apple/sources/content/house-level.json`, containing layout, visual hierarchy and section metadata. The exported content preserves existing structure, IDs, order and labels with bounded numeric differences recorded in the plan. Generated JSON is committed delivery data, not another authoring surface.

The Swift loader exposes immutable typed data to existing gameplay and presentation consumers. Keep `DungeonLayout` as a small compatibility interface while removing its independently maintained spatial literals. Rules, input, swept collision/navigation algorithms, action timing, damage, progress and visibility algorithms remain Swift. Blender supplies positions, dimensions, connections and supported semantic tags; it does not execute gameplay or replace the engine.

Use the same exported definition for runtime scene construction and house-image production. A Debug Simulator bridge exports actual resolved geometry, including Swift Float32 transforms and generated caps, for headless Blender capture. It avoids a second Python geometry/matrix resolver and does not make Swift the layout author. Bind the resulting images to saved-source, world-manifest, level-JSON and producer provenance. Capture matching depth geometry under stable named parents, retaining storey/section/opening roles, opaque caps and child clipping. Actors continue through the existing rig/pose/sprite pipeline. The canonical [asset pipeline](../sprite-asset-pipeline.md) owns file paths, coordinate conventions and regeneration commands.

Validate IDs, references, numeric bounds, transforms and semantic coverage before publishing or accepting the resource. Invalid or missing content blocks startup with recovery guidance; no stale hard-coded fallback or second production layout is retained. Authoring sources, linked assets and exporter provenance remain distinct from generated runtime files. Export deliberately from a saved source in a separate process without silently saving the artist's open document.

## Alternatives and consequences

| Option | Assessment |
| --- | --- |
| Keep all placement in Swift | Simple for the original greybox, but makes environment authoring and reuse increasingly code-dependent |
| Edit Blender and Swift layouts independently | Rejected: duplicated geometry, tags and room/section ownership can drift |
| Blender source plus a bounded checked data contract | Selected: one editable level, existing Swift algorithms and one generated runtime definition |
| Replace RealityKit or add a generic world framework | Unnecessary for this migration and outside its scope |

The exporter/loader contract is a maintained boundary. Source primitive RGB/unlit intent is captured under fixed shader/light settings; native controls consume roughness/metallic fields, while images retain the fixed capture profile. Arbitrary textures/nodes and unsupported Principled settings are rejected. Changing geometry or visibility ownership can invalidate house images and requires the corresponding checks/capture. Ordinary combat/input changes need no level export. This slice adds no streamed world, arbitrary mesh navigation/physics, new building or art direction. The retired bridge editor/exporter is not restored.

## Verification gates

Export/capture parity, portable and scratch-source controls, the full standard check, twelve rendered routes, ten static views and normal Release startup pass. The [verification report](../reviews/blender-world-authoring.md) records source-bound evidence; the [plan](../prototype-plan.md#verification-status) owns remaining review gates. Phone performance, merge and delivery are not claimed. Preserve these gates for later content changes:

1. Export the current house with complete layout/visual/section coverage and compare it with the pre-migration content, including both stairs, doors, floors, encounter and pickup markers.
2. Reject malformed resources and stale exports; verify source/provenance and packaged bytes without requiring Blender in normal app checks.
3. Preserve actual scene-owner transforms, collisions, floor/section membership, cap/clipping and image bindings. Demonstrate semantic or pixel identity where claimed; preserve failed evidence.
4. Run the standard check, actual Release startup and ordinary Simulator routes for the mission, pressure, pursuit, cutaways, wall contact and shortcut/Retry. Static images do not replace these routes.
5. Resolve dependency review findings and request Claude's independent review before an authorised merge or delivery. TestFlight 59 remains the delivered control; phone performance and any new upload retain their own gates.

## Supersession

This changes the active level-authoring ownership in ADRs 0023/0024 and the Swift-source snapshot direction in ADRs 0027/0030. It retains their gameplay, rendering/depth, resource-budget and verification decisions where still applicable. Original records and release evidence remain intact.
