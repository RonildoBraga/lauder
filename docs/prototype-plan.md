# Lauder — current prototype plan

**Updated:** 1 December 2026. This document owns active scope, input, verification status and next gates. The [walkthrough](gameplay-script.md) describes the player experience; [architecture](architecture.md) and the [asset pipeline](sprite-asset-pipeline.md) own implementation contracts. Earlier chronology remains in [history](history/README.md).

## Current scope

One anonymous hero explores an outdoor site and a house with ground, upper and cellar levels. Recover the cellar package and return to the southwest street exit. Two persistent sentries pursue independently through doors and stairs. Routes remain open during combat; killing both guards or visiting upstairs is optional.

Sword, directional Guard, Dodge, Focus, sprint and stamina form the combat/travel loop. Guards alternate a committed thrust and broad sweep. The upstairs control or inside latch opens a service shortcut. Death Retry retains that shortcut and resets encounters, package and medicine; Pause Restart resets everything. The medical reserve restores up to 40 health once per life independently of the mission package.

[#329](https://github.com/RonildoBraga/lauder/issues/329) assigns a content-authoring migration, not a new map or gameplay change: make the saved Blender house the source for layout, visual hierarchy and section metadata, then consume its generated level data in Swift. [ADR 0031](decisions/0031-blender-level-authoring.md) defines that boundary. Preserve the existing route, geometry, encounters, interactions, camera, collision and pursuit behaviour during the first export. No engine change, streaming, arbitrary mesh physics, navmesh, campaign/progression system or new artwork is assigned.

[#333](https://github.com/RonildoBraga/lauder/issues/333) assigns a sunset lighting profile authored in Blender, shared by captures/native lights, and a current-project preview. [ADR 0032](decisions/0032-shared-sunset-lighting.md) preserves the route, camera, four floor presets and gameplay boundaries while changing lighting ownership/atmosphere.

## Rendering and asset scope

The fixed camera is orthographic, 35° downward pitch / 45° yaw. Debug without `--sprite-pilot` retains the 3D control. The unmerged scene-sprite branch uses the candidate by default in Release; the existing TestFlight binary remains unchanged.

| Element | Scene-sprite candidate | Delivered build 59 |
| --- | --- | --- |
| Hero and sword/shield | Six clips / 416 image frames on matching depth geometry | Same hero/equipment sprites |
| Sentries and swords | Nine clips / 736 frames; one shared orange, long-sword/no-shield family | Live 3D mannequins |
| House, floors and stairs | Isolated part images under existing visibility owners | 3D house and bounded workshop face atlas |
| Outdoor terrain, Focus/warnings, cleared/exit markers, UI and sound | Existing native presentation | Same |

The canonical [pipeline](sprite-asset-pipeline.md) owns image counts, allocation limits and capture requirements. [ADR 0030](decisions/0030-scene-sprite-presentation.md) preserves measured allocations and provisional-budget misses. Images supply appearance/depth; rules still own collision, actions, membership and damage. The #329 authoring migration must not change those boundaries or claim new rendering acceptance.

## Delivery status

**Delivered control:** TestFlight 0.1.0 (59), source `b6afe348d0fbebef3e4528e041a80baa395b22ed`. [PR #326](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225) records successful Apple processing, existing-tester access and exact notes. It includes accepted cutaways and doorway fixes, with hero sprites, 3D sentries and the workshop texture.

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

- **Scene sprites / #327:** the [source-bound report](reviews/scene-sprites.md) records its original standard check, all-frame Stage parity, six rendered routes, ten static views and normal Release startup. Those results remain historical. #331 addresses #328's explicit legacy-renderer selection and runtime-threshold alpha findings with regression tests; independent review of the combined stack remains an integration gate.
- **Sampler contract / #325:** merged into main as `dd8d428`. The standard check compiles the offline sampler with the recipe's own source list, separately from the app build.
- **Initial Blender migration / `5b97800`:** saved-source export, both runtime snapshot commands and four genuine image bakes verified. The full `./scripts/check` passed, including seven portable level tests, malformed runtime/alias/clipping/renderer-mode cases and hosted native tests (160.994 s native-test interval). Fifteen independent headless Blender scratch controls passed without altering that source.
- **Initial migration parity:** bootstrap-to-authored export preserved structure, IDs, order and labels; maximum numeric difference was **1.61853 × 10⁻⁶**. The [original source-bound report](reviews/blender-world-authoring.md) retains the earlier source hashes and actor-image parity. The canonical [pipeline budget table](sprite-asset-pipeline.md#packing-budgets-and-provenance) owns the last verified house/combined allocation.
- **Initial rendered migration / `5b97800`:** all twelve ordinary Simulator routes passed: **69 steps / 19,393 frames**, with actual scene bindings checked on every frame. Ten static views, the legacy workshop pursuit route and no-argument Release startup passed. Release packaging preserved the checked world resource, three manifests and all eight scene PNG pages byte for byte. The [source-bound report](reviews/blender-world-authoring.md) records that baseline evidence and its limits.
- **Saved floor Collections follow-up:** implemented in the 480,470-byte canonical source, hash `ff138cdbe717771f3b170bb2a94e282f922e7b744b5ac0977b0e8ac52572da4c`. The [source-bound follow-up report](reviews/blender-floor-collections.md) binds that source to its runtime JSON `240d28e4…`; these hashes describe the floor-Collections checkpoint, not the sunset export. All four View Layers were independently reloaded/exported with identical JSON; **All levels** restores the complete default, including all 46 wall/roof objects. Nine portable level tests and 26 independent headless source controls pass. The [follow-up report](reviews/blender-floor-collections.md) tracks this source separately. Fresh house/workshop captures preserve image bytes; full standard/native checks, five rendered routes (36 steps / 9,694 frames), Release startup and two invalid-resource recovery screens pass. Claude review, merge and deployment remain pending.
- **Shared sunset lighting / #333:** saved authoring/export and profile consumers are implemented. The 480,561-byte source has SHA-256 `ecb7cdf41bc2fa89382a362c10b384867609e86633abb575def4e7a9198ef34b`; schema-2 JSON is `d05624b8c46f05863c89fdad49a462870006c62c4e37e81bced3eaede5874f2c`. Layout/presentation remain exactly equal to the previous JSON. Five portable lighting tests, ten portable world tests and 37 headless source controls pass; all four floor presets export identical data. Valid preview selects Material, Solid restores editing, and invalid/hidden SUN data refuses without changing mode; source hashes stay unchanged. The live panel works, replaces the obsolete panel and preserves MCP. All four genuine sunset captures pass portable validation; the [pipeline table](sprite-asset-pipeline.md#packing-budgets-and-provenance) owns their measured allocations. Full standard/native checks and the Release build are running; rendered app comparisons remain pending. Earlier reports stay source-bound; review, merge, deployment and new phone results are not claimed.
- **Device limits:** terrain-aware sprite feet, some hero pose compositions, layered reactions, dynamic image lighting/shadows and sustained mobile memory/frame pacing remain unverified or diagnostic. Low opaque caps can cover the lowest feet or ground cues.

Use `./scripts/check` as the standard source/build/native-test gate. `./apple/scripts/playtest --list` owns the scenario inventory; normal routes use shared inputs rather than injected outcomes. Static captures, source tests, rendered routes, human feedback and phone measurements establish different results.

## Next gate

Complete the full standard/native check and Release build, then compare outdoor/indoor/stair readability, floor isolation and actual no-argument Release startup. Preserve the checked source/preview behaviour and fresh capture provenance. Record final exact-source results, allocations and Unlit/calibration limits before independent review; portable capture success does not establish the app result.

Then obtain Claude's independent review of the prepared lighting change and its #328/#331 dependencies before any separately authorised merge or delivery. Prior source/native/rendered results do not establish the sunset change. Preserve TestFlight 59 as the delivered control. [#323](https://github.com/RonildoBraga/lauder/issues/323) remains a separate guard attack-range issue; this task does not silently change combat.
