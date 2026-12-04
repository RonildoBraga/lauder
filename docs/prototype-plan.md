# Prototype plan

This plan owns current scope, verification and next gates. The [architecture](architecture.md), [asset pipeline](sprite-asset-pipeline.md) and [ADR 0038](decisions/0038-sprite-only-presentation.md) own responsibilities and rendering decisions.

## Current scope

One hero explores the outdoor site and a 20 × 9 metre single-floor house. Keep realistic openings, the service shortcut, free traversal and two persistent pursuing sentries. Recover the rear-room package and return to the street exit. Optional hall medicine restores up to 40 health once per life; the adjacent control opens the rear route. No upper floor, cellar, stairs or stair holes remain in the playable source. The maintainer authorised this simplification in [#360](https://github.com/RonildoBraga/lauder/issues/360); [ADR 0039](decisions/0039-single-floor-gameplay-slice.md) records it. The [walkthrough](gameplay-script.md) owns route details.

Keep the existing sword/Guard/Dodge/Focus/stamina/sprint rules, action commitment and attack telegraphs. This rendering migration does not add a party, firearms, new enemies, map expansion, progression, story or detailed artwork.

## Rendering and asset scope

Use one sprite renderer in Debug and Release: hero/equipment, shared sentry appearance and independently visible house parts on capture-matched depth surfaces. Continuous movement and facing are independent of eight-direction image selection. Keep the orthographic 35° pitch / 45° yaw camera. Outdoor terrain, gameplay cues and UI retain their simple presentation.

Blender owns the ground-floor house, inspection Collections, rig/Actions and lighting. The assigned [connected exterior-wall correction](#connected-exterior-wall-authoring--in-progress) replaces the old numeric-control wall assembly with a real connected mesh and generated delivery cache. Bake static sunset/candle appearance; sample a small baked field for approximate actor colour. Keep existing visibility ownership, sealed interiors, pivots, alpha/depth and animation coverage. The [pipeline](sprite-asset-pipeline.md) owns actual image data and budgets.

The maintainer explicitly removed the requirement to retain a native renderer until a phone comparison. No native fallback or comparison selector remains a product requirement. Supported-device shadows and sustained sprite performance still need evidence; removal is not a performance pass.

## Delivery status

Latest delivered internal TestFlight build: **0.1.0 (61)**, source `415ded540628d20e0a17a0b167e9c9d03bfdae99`, using the sprite presentation. Apple reports `COMPLETE` / `VALID`, internal beta availability and unchanged existing tester access; English (Australia) notes are written/read back. The [delivery report](reviews/sprite-stabilization-testflight.md) records actual source, checks, signed archive and resource evidence. This is a normal clean-main release; installation, palette acceptance and sustained phone performance remain unverified.

[PR #358](https://github.com/RonildoBraga/lauder/pull/358) merged the stabilization with the exact reviewed tree. The earlier [native build 60](reviews/house-shell-testflight.md) and its physical observations remain historical. The maintainer cancelled an earlier build-61 attempt before archive/upload on 2 December; the 3 December “proceed” assignment separately authorized the completed sprite delivery.

Earlier mixed/sprite/native experiments and physical observations remain source-bound in [history](history/README.md). Native #346's first Release control recording held 60 fps but began Fair, became Serious, and did not confirm the complete route. It is neither a cooled baseline nor evidence for sprite efficiency.

## Input and interaction contract

| Action | Keyboard | PS5 / Xbox | Touch |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Movement stick |
| Attack | F | R1 / RB | Attack |
| Sprint | Hold Shift | Toggle L3 / left stick click | Run / Walk toggle |
| Hold Guard | Q | L1 / LB | Guard |
| Dodge | Space | Circle / B | Dodge |
| Focus / unfocus enemy | Tab | R3 / right stick click | Focus / Unfocus |
| Pause / resume | Escape | Options / Menu | Pause / Resume |
| Menu confirm / outcome Retry | E | Cross / A | Dedicated menu/Retry target |

Movement is camera-relative. Guard holds facing while moving slowly; Focus permits strafe/retreat toward an eligible target. Sprint temporarily faces travel. Accepted attacks/dodges retain their committed direction. Priority is **Pause → fresh Focus → Dodge → Guard → Attack**. Fresh Focus consumes simultaneous Attack/Dodge edges while preserving held Guard; the late-recovery buffer stores at most one future action.

Source/lifecycle changes cancel captures and require neutral input. Pause freezes actors/timers without replaying commands. Every touch finger must lift, including a centred-stick contact, before release guidance clears. Focus survives Pause/interruption and clears on Retry/defeat. The foreground game stays awake, including Pause; leaving restores normal idle locking. [Touch controls](touch-controls.md) records capture details.

## Verification status

The one-floor candidate `fa2ed69` passes the full standard check: **368 Debug and five optimized Release tests**, no failures/skips. Eight actual rendered routes pass **54/54 steps across 16,525 frames**: direct mission, medicine detour, shortcut/death Retry, doorway pursuit, two-guard pressure, wall contact, sealed cutaways and defence. Every route remains at elevation zero with the sprite renderer. Raw pressure traces independently confirm both guards performing active attacks within 2.4 m of the hero after the escape; earlier home attacks cannot satisfy that gate.

Saved-source/export/shell and actual owner/duplicate-shadow/cap/section-colour controls pass. Fresh outputs contain one 720-cell tint field and 70 house frames on two pages (**9,905,664 logical RGBA bytes**, down from 25,675,520). Combined production allocation is **100,925,120 bytes** under the unchanged 112 MiB cap; the 8 MiB house aspiration is still missed. These are source dimensions, not measured device residency or thermal savings. The two preparation sounds are reproducible generated assets; human audibility and OS audio behaviour remain unverified. [PR #361](https://github.com/RonildoBraga/lauder/pull/361) retains CI/Claude review and merge gates; no new phone install, profile or TestFlight upload is claimed.

The [3 December phone check](reviews/sprite-phone-validation.md) directly installed and measured sprite Release source `837eb1b` before the later review fixes. The maintainer confirmed the invited route and smooth feel; the trace stayed near 60 fps and Fair. Hardware shadow controls work on a lit receiver but not on the tested unlit receiver. This is not acceptance of later atlas changes, a cooled Nominal baseline, a new TestFlight upload or a completed production shadow method.

The sprite-only migration [#356](https://github.com/RonildoBraga/lauder/pull/356) merged as `be6a55a`; Claude's final re-review confirms all nine findings fixed. [#357](https://github.com/RonildoBraga/lauder/issues/357)'s follow-ups merged through [#358](https://github.com/RonildoBraga/lauder/pull/358), with [CI #391](https://github.com/RonildoBraga/lauder/actions/runs/47001047128) passing on the exact reviewed tree. The archive's full check on delivered source `415ded5` records 383 Debug and five optimized Release passes, no failures/skips. The [delivery report](reviews/sprite-stabilization-testflight.md) and [migration review](reviews/sprite-only-migration.md) retain source-bound evidence. [#355](https://github.com/RonildoBraga/lauder/issues/355) keeps the unresolved shadow, appearance and sustained-performance criteria.

The isolated shadow study rejected an occlusion-material overlay because it changed floor pixels without a caster. Initial grounding controls had no positive result. A later near-contact fixture produces a thin floor shadow with a lit receiver in both camera types, but none on its unlit receiver; the phone reproduces that material distinction. Additional Simulator emissive-receiver and unlit-caster controls establish no production-compatible shadow method; see the [shadow follow-up](reviews/sprite-only-migration.md#near-contact-shadow-follow-up).

The earlier sprite migration removed the native runtime/comparison paths. The maintainer also specifically approved the retired room source and the three unused canonical candle-pilot objects; these are removed while preserving actual house geometry, floor inspection presets, animation sources and the production lighting rig. The open artist document and unrelated audio work remain untouched. The [migration review](reviews/sprite-only-migration.md) records the removal controls and verification.

### Connected exterior-wall authoring — in progress

The maintainer confirmed that the house should be a continuous hollow shell with actual door/window holes. [#362](https://github.com/RonildoBraga/lauder/issues/362) and [ADR 0040](decisions/0040-connected-exterior-wall-mesh.md) track this correction. The existing control-generated boxes did not establish a connected authoring mesh; the one-floor results above do not verify this new source.

Keep the same footprint, floor, internal rooms, mission, two sentries, controls and sprite renderer. Create one connected exterior-wall solid; keep roof, floor and interior partitions separate. Generate the bounded exact-box delivery cache from the evaluated mesh, preserving section roles and current export contracts. Window presentation seals must preserve hidden interiors without blocking baked light or becoming a second physical wall.

Completion requires:

- Saved-source checks proving connected/manifold wall geometry, real door/window apertures and exact source/cache shape and material agreement. Unsupported edits fail clearly; stale/edited caches block export until an explicit update.
- Mutation checks for source edits, cache edits, apertures and material assignments, plus independent source/cache visibility and no duplicate exported or physical shadow owners.
- Derived collision checks at filled corners, clear doors and movement-blocking window sills; genuine refreshed level, light-field and house-image outputs with current producer provenance and unchanged budgets.
- Standard Debug/optimized Release checks and rendered traversal, pursuit, wall-contact, doorway/cutaway, recovery and Retry routes. Inspect the actual saved source in Blender separately from runtime cutaway views.
- Claude's independent review, with outstanding findings addressed before any authorised merge. Phone acceptance, profiling and delivery remain separate steps.

Implementation is in progress. No connected-mesh test pass, rendered result, review completion, merge or new phone delivery is claimed here yet.

## Next gate

The one-floor revision and focused combat-feedback pass in [#360](https://github.com/RonildoBraga/lauder/issues/360) / PR #361 are the dependency for the [#362](https://github.com/RonildoBraga/lauder/issues/362) connected-mesh correction. Complete its source, refreshed-output and gameplay checks, then request Claude's review. PR #361's local results above remain source-bound; CI/review and merge gates are not waived by this follow-up. The existing TestFlight 61 remains the older three-floor release; neither revision is delivered. [#343](https://github.com/RonildoBraga/lauder/issues/343)'s upstairs-specific human experiment is superseded in scope, not validated as enjoyable.

Keep enemy preparation, impact and successful-defence sounds clear using the existing generated-sound pipeline. [#330](https://github.com/RonildoBraga/lauder/issues/330)'s wider audio/FX investigation and draft comparison backend are not adopted wholesale. Audible quality, Silent mode, music mixing and real OS interruption behaviour remain physical checks.

Record the connected-mesh results in the verification section before requesting review. No phone install, profiling, merge or new upload is implied by this assignment.

Production actor shadows, palette acceptance and sustained phone efficiency stay open in [#355](https://github.com/RonildoBraga/lauder/issues/355). Reducing scene complexity is not measured thermal evidence. Earlier source-bound reports above remain historical.
