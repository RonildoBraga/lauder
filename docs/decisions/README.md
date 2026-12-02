# Decision records

Records retain their original assignments, alternatives and evidence. An old status line describes that record's checkpoint; the [current plan](../prototype-plan.md) owns live scope and review/release gates. The [architecture](../architecture.md) describes current ownership. Do not interpret a historical accepted decision as an instruction to restore its implementation.

## Current foundations

| Record | What remains applicable |
| --- | --- |
| [0001 — Swift/RealityKit](0001-engine.md) | Apple-native engine and interface direction; its original party, perspective and level-import context is historical |
| [0002 — Blender authoring](0002-blender-source-of-truth.md) | Saved-source/provenance discipline; bridge tooling is retired and the current house contract is ADR 0031 |
| [0022 — Single-hero duel](0022-single-hero-graybox-duel.md) | Gameplay-first reset and retained input/rules/presentation boundaries; the original flat arena is superseded |
| [0023 — Basic rig and dungeon](0023-basic-rig-dungeon-prototype.md) | Basic mannequin poses and shared layout; initial corridors and editable Swift literals are superseded |
| [0024 — Outdoor/house](0024-outdoor-house-prototype.md) | Outdoor travel, sprint and floor/ramp ownership; later free traversal, sealed sections and Blender authoring amend its first slice |
| [0025 — Hybrid sprite experiment](0025-hybrid-sprite-experiment.md) | Bounded hybrid rendering and independent quality gates; original flat-card results remain historical |
| [0026 — Capture-matched depth](0026-capture-matched-sprite-depth.md) | Frame-matched geometry and six-state sprite payload; wider pose/terrain/performance limits remain |
| [0027 — Workshop textures](0027-workshop-texture-pilot.md) | Retained bounded Debug control; its build-59 Release use is historical and the scene candidate uses ADR 0030 |
| [0029 — Sealed sections](0029-sealed-section-cutaway-pilot.md) | Adopted opaque cutaways and concealed interior ownership; house/tall/passage evidence remains source-bound |
| [0030 — Scene sprites](0030-scene-sprite-presentation.md) | Retained Debug hero/sentry/modular-house comparison, shared resources and fixed image budgets; ADR 0037 supersedes its default-candidate status |
| [0031 — Blender level authoring](0031-blender-level-authoring.md) | Implemented single editable house source and generated layout/visual/section data; source/native/rendered checks pass, independent review pending |
| [0032 — Shared sunset lighting](0032-shared-sunset-lighting.md) | Blender SUN profile shared by capture/native consumers and a checked session preview; source/capture checks pass, app/rendered gates pending |
| [0033 — Candle-lighting pilot](0033-candle-lighting-pilot.md) | Aligned three-floor footprints and historical neutral-light diagnostic; phone appearance rejected, broader isolation inconclusive |
| [0034 — Room lighting comparison](0034-room-lighting-comparison.md) | Assigned Cycles/native lighting and sprite/3D study, simpler generated shell authoring and bounded camera-cutaway assessment; production adoption pending |
| [0035 — Playable house lighting](0035-playable-house-lighting.md) | Sunset/candle native house with linked geometry, floor receivers and physical shadow shell; ADR 0037 adopts it for normal releases |
| [0036 — Full-house shell authoring](0036-house-shell-authoring.md) | Assigned explicit shell construction with shared footprint/stair references, coherent opening edits and preserved runtime sections; parity and review gates in the plan |
| [0037 — Native house rendering](0037-native-house-rendering.md) | Maintainer-selected native Release renderer, retained Debug comparisons and optimized startup/resource-isolation checks |

These records have different degrees of retained scope. Their inclusion does not approve additional content, new rendering systems or every proposed follow-up.

## Historical bridge decisions

The [single-hero reset](0022-single-hero-graybox-duel.md) supersedes the active bridge/squad runtime. These records preserve its decisions; shared ideas survive only where the current architecture and source use them.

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
| [0018](0018-runtime-boundaries.md) | Bridge runtime responsibilities and contract checks |
| [0019](0019-dodge-roll.md) | Whole-pawn bridge dodge |
| [0020](0020-lock-on.md) | Bridge targeting/lock |
| [0021](0021-paired-weapons.md) | Paired squad weapons |

The [history index](../history/README.md) links creative references, prototype chronology, verification records and the preserved bridge checkpoints. Keep record numbers and paths stable when adding a new decision or a scoped supersession note.
