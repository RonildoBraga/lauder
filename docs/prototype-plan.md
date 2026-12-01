# Lauder — current prototype plan

**Updated:** 2 December 2026. This document owns active scope, input, verification status and next gates. The [walkthrough](gameplay-script.md) describes the player experience; [architecture](architecture.md) and the [asset pipeline](sprite-asset-pipeline.md) own implementation contracts. Earlier chronology remains in [history](history/README.md).

## Current scope

One anonymous hero explores an outdoor site and a house with ground, upper and cellar levels. Recover the cellar package and return to the southwest street exit. Two persistent sentries pursue independently through doors and stairs. Routes remain open during combat; killing both guards or visiting upstairs is optional.

Sword, directional Guard, Dodge, Focus, sprint and stamina form the combat/travel loop. Guards alternate a committed thrust and broad sweep. The upstairs control or inside latch opens a service shortcut. Death Retry retains that shortcut and resets encounters, package and medicine; Pause Restart resets everything. The medical reserve restores up to 40 health once per life independently of the mission package.

[#329](https://github.com/RonildoBraga/lauder/issues/329) assigns a content-authoring migration, not a new map or gameplay change: make the saved Blender house the source for layout, visual hierarchy and section metadata, then consume its generated level data in Swift. [ADR 0031](decisions/0031-blender-level-authoring.md) defines that boundary. Preserve the existing route, geometry, encounters, interactions, camera, collision and pursuit behaviour during the first export. No engine change, streaming, arbitrary mesh physics, navmesh, campaign/progression system or new artwork is assigned.

[#333](https://github.com/RonildoBraga/lauder/issues/333) assigns a sunset lighting profile authored in Blender, shared by captures/native lights, and a current-project preview. [ADR 0032](decisions/0032-shared-sunset-lighting.md) preserves the route, camera, four floor presets and gameplay boundaries while changing lighting ownership/atmosphere.

The maintainer's [#335 assignment](https://github.com/RonildoBraga/lauder/issues/335) authorises a one-room candle-lighting pilot and equal cellar/ground/upper footprints. The saved house now uses the ground's 20 × 9 metre interior footprint with vertically aligned exterior walls and retained stair openings/endpoints. [ADR 0033](decisions/0033-candle-lighting-pilot.md) keeps the lighting comparison separate from normal gameplay and its baked controls.

The maintainer now assigns the full-house connected-shell migration in [#337](https://github.com/RonildoBraga/lauder/issues/337#issuecomment-7323984797). [ADR 0036](decisions/0036-house-shell-authoring.md) retains those aligned floors, both stairs and selective wall/roof cutaways while replacing manual structural assembly with explicit generation. This does not authorise merge, release or a new map. The [house guide](../blender/levels/house/README.md#update-the-connected-shell) defines the bounded supported controls.

## Rendering and asset scope

The fixed camera is orthographic, 35° downward pitch / 45° yaw. Debug without `--sprite-pilot` retains the 3D control. The unmerged scene-sprite branch uses the candidate by default in Release; the existing TestFlight binary remains unchanged.

| Element | Scene-sprite candidate | Delivered build 59 |
| --- | --- | --- |
| Hero and sword/shield | Six clips / 416 image frames on matching depth geometry | Same hero/equipment sprites |
| Sentries and swords | Nine clips / 736 frames; one shared orange, long-sword/no-shield family | Live 3D mannequins |
| House, floors and stairs | Isolated part images under existing visibility owners | 3D house and bounded workshop face atlas |
| Outdoor terrain, Focus/warnings, cleared/exit markers, UI and sound | Existing native presentation | Same |

The canonical [pipeline](sprite-asset-pipeline.md) owns image counts, allocation limits and capture requirements. [ADR 0030](decisions/0030-scene-sprite-presentation.md) preserves measured allocations and provisional-budget misses. Images supply appearance/depth; rules still own collision, actions, membership and damage. The #329 authoring migration must not change those boundaries or claim new rendering acceptance.

The #335 Debug diagnostic adds only neutral idle headings for a hero and guard, drawn on existing depth surfaces/normals beside a source-derived native 3D room. It is a fixed-pose lighting proof, not animated neutral gameplay or relighting of the existing house images. The Blender **Exterior light control** remains a global authoring control; room-filtering results come from the separate rendered diagnostic.

## Delivery status

**Delivered control:** TestFlight 0.1.0 (59), source `b6afe348d0fbebef3e4528e041a80baa395b22ed`. [PR #326](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225) records successful Apple processing, existing-tester access and exact notes. It includes accepted cutaways and doorway fixes, with hero sprites, 3D sentries and the workshop texture.

**Current lighting cable preview:** signed Debug **0.1.0 (59.340)**, source `c2163c7`, is directly installed and left playable on the baseline iPhone. The [full-house report](reviews/playable-house-lighting.md) records sunset/candle controls, six Simulator routes, two physical routes, packaged hashes, preserved data and persistent preview startup. The maintainer accepted the earlier corrected static room appearance and assigned this extension in [#339](https://github.com/RonildoBraga/lauder/issues/339); [PR #340](https://github.com/RonildoBraga/lauder/pull/340) remains in review. Sustained performance, human control/appearance feedback and permanent adoption remain separate gates. Earlier [room](reviews/room-lighting-phone.md) and [candle](reviews/candle-lighting-phone.md) evidence retains its original source. TestFlight 59 remains the distributed control.

[PR #328](https://github.com/RonildoBraga/lauder/pull/328), source `ad03605`, remains open and undelivered. [PR #331](https://github.com/RonildoBraga/lauder/pull/331) / #329 is stacked on that candidate. Earlier build 57 phone acceptance, cable preview 58.4 (`cacee35`), signed archives and release evidence remain attributed to their original records in the [history index](history/README.md) and [#320](https://github.com/RonildoBraga/lauder/pull/320). Processing/access, physical acceptance and sustained device performance are separate claims.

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

- **Current full-house shell / #337:** implemented against `f148a94`, preserving world/candle JSON byte for byte. The [source-bound report](reviews/house-shell-authoring.md) records the new saved source, 19 shell tests, cold-session UI, 49 exporter checks, full standard/native check, genuine dependent captures and six Simulator routes (44 steps / 16,290 frames). Footprint/stairs remain fixed references; hall width and internal partition height are the supported edits. Source construction, aligned floors and runtime cutaway ownership pass; Claude review is pending before merge. The installed phone preview and distributed TestFlight control are unchanged.
- **Scene sprites / #327:** the [source-bound report](reviews/scene-sprites.md) records its original standard check, all-frame Stage parity, six rendered routes, ten static views and normal Release startup. Those results remain historical. #331 addresses #328's explicit legacy-renderer selection and runtime-threshold alpha findings with regression tests; independent review of the combined stack remains an integration gate.
- **Sampler contract / #325:** merged into main as `dd8d428`. The standard check compiles the offline sampler with the recipe's own source list, separately from the app build.
- **Initial Blender migration / `5b97800`:** saved-source export, both runtime snapshot commands and four genuine image bakes verified. The full `./scripts/check` passed, including seven portable level tests, malformed runtime/alias/clipping/renderer-mode cases and hosted native tests (160.994 s native-test interval). Fifteen independent headless Blender scratch controls passed without altering that source.
- **Initial migration parity:** bootstrap-to-authored export preserved structure, IDs, order and labels; maximum numeric difference was **1.61853 × 10⁻⁶**. The [original source-bound report](reviews/blender-world-authoring.md) retains the earlier source hashes and actor-image parity. The canonical [pipeline budget table](sprite-asset-pipeline.md#packing-budgets-and-provenance) owns the last verified house/combined allocation.
- **Initial rendered migration / `5b97800`:** all twelve ordinary Simulator routes passed: **69 steps / 19,393 frames**, with actual scene bindings checked on every frame. Ten static views, the legacy workshop pursuit route and no-argument Release startup passed. Release packaging preserved the checked world resource, three manifests and all eight scene PNG pages byte for byte. The [source-bound report](reviews/blender-world-authoring.md) records that baseline evidence and its limits.
- **Saved floor Collections follow-up:** implemented in the 480,470-byte canonical source, hash `ff138cdbe717771f3b170bb2a94e282f922e7b744b5ac0977b0e8ac52572da4c`. The [source-bound follow-up report](reviews/blender-floor-collections.md) binds that source to its runtime JSON `240d28e4…`; these hashes describe the floor-Collections checkpoint, not the sunset export. All four View Layers were independently reloaded/exported with identical JSON; **All levels** restores the complete default, including all 46 wall/roof objects. Nine portable level tests and 26 independent headless source controls pass. The [follow-up report](reviews/blender-floor-collections.md) tracks this source separately. Fresh house/workshop captures preserve image bytes; full standard/native checks, five rendered routes (36 steps / 9,694 frames), Release startup and two invalid-resource recovery screens pass. Claude review, merge and deployment remain pending.
- **Lighting candidate / #333 / #334:** shared saved SUNs, profile consumers and the session preview are implemented. The [source-bound report](reviews/sunset-lighting.md) records five portable lighting tests, ten world tests, 37 headless source controls, four genuine image bakes, the full standard/native check, four rendered routes (22 steps / 8,545 frames), six static views and normal Release startup. Geometry was unchanged at that recorded checkpoint; #335's resized source has its own evidence. The maintainer clarified that interiors must be candlelit: the global sunset result is not accepted as final lighting. #334 remains a draft; no merge, deployment or new phone result is claimed.
- **Aligned house / candle pilot / #335:** source alignment and the separate diagnostic are implemented; the [original report](reviews/candle-lighting-pilot.md) retains source/allocation checks, the unsupported Simulator sun-exclusion failure and limited native-Mac observations. The [physical iPhone follow-up](reviews/candle-lighting-phone.md) passes both basic fixed-pose indoor comparisons on the A15 GPU. Exterior/upper negative pairs remain inconclusive because their positive-response controls fail. The maintainer did not accept the appearance and requested an approach review. Complete room/floor isolation, moving gameplay and sustained phone performance remain unverified; candle relighting is not adopted in normal gameplay.
- **Room comparison / #337:** source/export and static sprite/3D controls are implemented; the [report](reviews/room-lighting-comparison.md) records six portable export, 29 resource-contract, nine shell and five headless exporter tests, the full standard build/Swift tests, six Simulator controls plus two labelled captures, and six native-Mac GPU controls. Genuine fixed-512 indirect bounce has a black zero-bounce control. The room proves three-control shell authoring; the playable house is unchanged. The [physical follow-up](reviews/room-lighting-phone.md) finds and removes the default IBL contribution, reproducing the darker target on A15. Sprite cast shadows, moving-actor GI, native cutaway shadows, outdoor camera cuts, maintainer visual acceptance and sustained phone performance remain adoption gates. The maintainer accepted the corrected appearance and assigned #339; Claude review and permanent adoption remain pending.
- **Playable house / #339:** the full standard check passes; 18 new portable mutations and read-only linked-source checks pass. Six rendered Simulator routes complete 40 steps / 11,084 lighting-validated frames across all floors. Signed phone preview 59.340 verifies 20 static controls and two ordinary routes (12 steps / 6,415 validated frames), plus preserved app data and normal playable reopening. Short Debug mean frame intervals are 17.84–18.67 ms with p99 39.85–42.02 ms; sustained 60fps/memory is not established. The [report](reviews/playable-house-lighting.md) records exact sources and limitations. Claude review and maintainer walk-around feedback remain pending; no merge or TestFlight change is claimed.
- **Device limits:** terrain-aware sprite feet, some hero pose compositions, layered reactions, dynamic image lighting/shadows and sustained mobile memory/frame pacing remain unverified or diagnostic. Low opaque caps can cover the lowest feet or ground cues.

Use `./scripts/check` as the standard source/build/native-test gate. `./apple/scripts/playtest --list` owns the scenario inventory; normal routes use shared inputs rather than injected outcomes. Static captures, source tests, rendered routes, human feedback and phone measurements establish different results.

## Next gate

The active [#337 shell assignment](https://github.com/RonildoBraga/lauder/issues/337#issuecomment-7323984797) has completed source parity, supported edit/update/revert, invalid-edit atomicity, all four saved floor views, geometric coverage, complete managed-structure regeneration, genuine dependent captures, standard checks and Simulator routes. The [shell report](reviews/house-shell-authoring.md) records exact sources and results. Claude must independently review the prepared PR before merging; the parent #340 stack retains its own review gates. No new phone installation, merge or TestFlight release is assigned.

The [#339 phone report](reviews/playable-house-lighting.md) retains its original source-bound lighting and gameplay evidence. The baked sprite paths remain comparisons; the native preview does not permanently retire them. TestFlight 59 remains the distributed control.

Preserve earlier ineffective candle controls as inconclusive rather than attributing later results to them. Dynamic actor GI, sprite relighting and sustained phone memory/frame pacing remain distinct acceptance questions. [#323](https://github.com/RonildoBraga/lauder/issues/323) remains a separate guard attack-range issue.
