# Decision records

[ADR 0038 — baked sprites](0038-sprite-only-presentation.md) owns current presentation. The [architecture](../architecture.md), [asset pipeline](../sprite-asset-pipeline.md) and [prototype plan](../prototype-plan.md) own runtime boundaries, production and live verification respectively.

Keep decision numbers and paths stable, and preserve original assignments, alternatives and evidence. [PR #356](https://github.com/RonildoBraga/lauder/pull/356)'s implementation under ADR 0038 changed the former rule that all original text stays in place: a superseded record may be a concise stub only when it links its complete original at an immutable checkpoint. In-place amendments must name the superseding decision. This preserves recovery and review history without retaining obsolete active instructions.

## Current foundations

| Record | Retained responsibility |
| --- | --- |
| [0001 — Swift/RealityKit](0001-engine.md) | Apple-native engine/interface direction |
| [0002 — Blender authoring](0002-blender-source-of-truth.md) | Saved-source/provenance discipline; current house export is 0031 |
| [0022 — Single hero](0022-single-hero-graybox-duel.md) | Gameplay/input/rules/presentation boundaries |
| [0023 — Basic rig](0023-basic-rig-dungeon-prototype.md) | Shared mannequin poses; its original dungeon is historical |
| [0024 — Outdoor house](0024-outdoor-house-prototype.md) | Outdoor travel and sprint; playable floor scope is now 0039 |
| [0026 — Capture-matched depth](0026-capture-matched-sprite-depth.md) | Per-frame depth geometry and image contracts; current renderer is 0038 |
| [0029 — Sealed sections](0029-sealed-section-cutaway-pilot.md) | Selective cutaways and concealed interiors |
| [0031 — Blender level source](0031-blender-level-authoring.md) | One editable house and generated spatial/visual data |
| [0032 — Sunset profile](0032-shared-sunset-lighting.md) | Source lighting profile; production bake policy is in the current pipeline |
| [0036 — Generated house pieces](0036-house-shell-authoring.md) | Earlier numeric controls; authoring authority superseded by 0040 |
| [0038 — Sprite-only presentation](0038-sprite-only-presentation.md) | One renderer, baked environment, actor tint, budgets and retirement boundaries |
| [0039 — Single floor](0039-single-floor-gameplay-slice.md) | One-floor gameplay scope and focused combat feedback |
| [0040 — Connected exterior mesh](0040-connected-exterior-wall-mesh.md) | Editable continuous wall solid, real apertures and generated exact-box delivery |

## Superseded experiments

Records [0025](0025-hybrid-sprite-experiment.md), [0027](0027-workshop-texture-pilot.md), [0030](0030-scene-sprite-presentation.md), [0033](0033-candle-lighting-pilot.md), [0034](0034-room-lighting-comparison.md), [0035](0035-playable-house-lighting.md) and [0037](0037-native-house-rendering.md) retain brief supersession links. Their original text and source-bound evidence remain accessible through immutable Git history. They no longer require native comparison modes or supply production commands.

## Historical bridge decisions

Records 0003–0021 describe the retired party/firearm/bridge prototype. Their stable paths and the [history index](../history/README.md) preserve context; they do not restore that runtime or artwork scope. Keep decision numbers/paths stable, but remove obsolete active instructions when a new decision supersedes them.

| Record | Earlier subject |
| --- | --- |
| [0003](0003-squad-movement.md) | Squad movement and orders |
| [0004](0004-brooklyn-bridge-opening.md) | Brooklyn Bridge opening |
| [0005](0005-squad-combat-experiment.md) | Squad combat experiment |
| [0006](0006-salvage-and-exploration-experiment.md) | Salvage experiment |
| [0007](0007-aiming-and-shot-feedback.md) | Firearm aiming and feedback |
| [0008](0008-weapon-feel-and-combat-plan.md) | Weapon feel and combat plan |
| [0009](0009-leader-cover.md) | Leader cover |
| [0010](0010-squad-weapons.md) | Squad weapons |
| [0011](0011-companion-combat.md) | Companion combat |
| [0012](0012-tactical-enemies.md) | Cover/flank/flush enemies |
| [0013](0013-relay-run.md) | Relay Run mission |
| [0014](0014-continuous-combat-arena.md) | Continuous combat arena |
| [0015](0015-weapon-variety-and-map-range.md) | Firearm variety and range |
| [0016](0016-combat-balance-and-readability.md) | Firearm balance and readability |
| [0017](0017-bridge-only-reset.md) | Earlier bridge-only reset |
| [0018](0018-runtime-boundaries.md) | Bridge runtime responsibilities and checks |
| [0019](0019-dodge-roll.md) | Whole-pawn bridge dodge |
| [0020](0020-lock-on.md) | Bridge targeting/lock |
| [0021](0021-paired-weapons.md) | Paired squad weapons |
