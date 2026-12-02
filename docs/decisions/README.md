# Decision records

[ADR 0038 — baked sprites](0038-sprite-only-presentation.md) owns current presentation. The [architecture](../architecture.md), [asset pipeline](../sprite-asset-pipeline.md) and [prototype plan](../prototype-plan.md) own runtime boundaries, production and live verification respectively.

## Current foundations

| Record | Retained responsibility |
| --- | --- |
| [0001 — Swift/RealityKit](0001-engine.md) | Apple-native engine/interface direction |
| [0002 — Blender authoring](0002-blender-source-of-truth.md) | Saved-source/provenance discipline; current house export is 0031 |
| [0022 — Single hero](0022-single-hero-graybox-duel.md) | Gameplay/input/rules/presentation boundaries |
| [0023 — Basic rig](0023-basic-rig-dungeon-prototype.md) | Shared mannequin poses; its original dungeon is historical |
| [0024 — Outdoor house](0024-outdoor-house-prototype.md) | Outdoor travel, sprint, floors and ramps |
| [0026 — Capture-matched depth](0026-capture-matched-sprite-depth.md) | Per-frame depth geometry and image contracts; current renderer is 0038 |
| [0029 — Sealed sections](0029-sealed-section-cutaway-pilot.md) | Selective cutaways and concealed interiors |
| [0031 — Blender level source](0031-blender-level-authoring.md) | One editable house and generated spatial/visual data |
| [0032 — Sunset profile](0032-shared-sunset-lighting.md) | Source lighting profile; production bake policy is in the current pipeline |
| [0036 — Connected shell](0036-house-shell-authoring.md) | Shared footprint/stair references and preserved section ownership |
| [0038 — Sprite-only presentation](0038-sprite-only-presentation.md) | One renderer, baked environment, actor tint, budgets and retirement boundaries |

## Superseded experiments

Records [0025](0025-hybrid-sprite-experiment.md), [0027](0027-workshop-texture-pilot.md), [0030](0030-scene-sprite-presentation.md), [0033](0033-candle-lighting-pilot.md), [0034](0034-room-lighting-comparison.md), [0035](0035-playable-house-lighting.md) and [0037](0037-native-house-rendering.md) retain brief supersession links. Their original text and source-bound evidence remain accessible through immutable Git history. They no longer require native comparison modes or supply production commands.

## Historical bridge decisions

Records 0003–0021 describe the retired party/firearm/bridge prototype. Their stable paths and the [history index](../history/README.md) preserve context; they do not restore that runtime or artwork scope. Keep decision numbers/paths stable, but remove obsolete active instructions when a new decision supersedes them.
