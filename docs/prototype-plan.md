# Lauder — current prototype plan

**Updated:** 1 December 2026. This plan describes the single-hero outdoor/house prototype. The [chronological record through build 57](history/prototype-plan-through-build-57.md) preserves earlier source/build receipts and superseded “in progress” gates. The [bridge checkpoint](milestones/bridge-prototype.md) preserves the retired project separately.

## Current scope

One anonymous hero explores around one house and its ground, upper and cellar floors. Recover the cellar package and bring it to the southwest street exit. Two persistent sentries can pursue and attack independently through doors and stairs. Routes remain open during combat; neither killing both enemies nor visiting upstairs is required to finish.

Sword, held directional Guard, Dodge, Focus, sprint and stamina form the combat/travel loop. A warned committed thrust and a broad sweep create different defensive choices. Normal successful hits cause damage; there is no compulsory character-switch/weak-point chain. The optional upstairs control or inside latch opens the service shortcut. Death Retry retains that shortcut but resets encounters, package and medicine; Pause Restart resets everything.

The [walkthrough](gameplay-script.md) records the player experience. [ADR 0022](decisions/0022-single-hero-graybox-duel.md), [0023](decisions/0023-basic-rig-dungeon-prototype.md) and [0024](decisions/0024-outdoor-house-prototype.md) record the reset and subsequent house extension. The earlier bridge, party switching, firearms, grenades and companion tactics are historical designs, not active systems. No settled campaign identity, inventory/progression framework, extra buildings or new art production is assigned by this plan.

## Assigned sprite extension

The maintainer assigns extending sprites to sentries and the house in [#327](https://github.com/RonildoBraga/lauder/issues/327). [ADR 0030](decisions/0030-scene-sprite-presentation.md) defines the candidate: two explicit actor appearances sharing one pipeline/presenter, plus isolated fixed-camera house-part images on exact depth proxies under existing visibility parents. The sentry retains its orange palette, 1.70 m sword, no shield and all current travel/sweep/thrust/hit states. Both instances share one resource set. House images replace the loaded workshop face page in the candidate; old controls stay Debug-only and mutually exclusive. Terrain, interface and spatial cues retain their current presentation. Rules, floors, collision, camera, damage and route goals are unchanged.

The captures and full standard check pass, including hosted Swift Testing and the all-frame Stage assembly comparison. Six rendered routes (40 steps / 11,694 frames), ten static comparisons and normal Release startup pass; the [verification report](reviews/scene-sprites.md) records actual coverage and limits. Claude review and any later merge/delivery remain gates. This is an unmerged candidate, not phone acceptance. Logical ceilings remain 32 MiB hero, 64 MiB shared sentry, 32 MiB house and 112 MiB combined. Refreshed hero pages are byte-identical to the earlier capture, with unchanged frames, clips and assembly.

TestFlight **0.1.0 (59)**, source `b6afe348d0fbebef3e4528e041a80baa395b22ed`, is the earlier hero-only presentation baseline, with [verified processing/access/notes](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225). It remains unchanged by this candidate; the table below separates their presentation scopes.

## Rendering and asset scope

Both use the fixed orthographic 35° downward pitch / 45° yaw camera. Debug without `--sprite-pilot` retains the 3D control; that flag selects the candidate. Release on this branch prepares the candidate by default, which does not change an already delivered TestFlight binary.

| Element | Unmerged candidate | Delivered TestFlight 59 control |
| --- | --- | --- |
| Hero, sword and shield | Six clips / 416 frames on capture-matched depth geometry; same page pixels | Same hero/equipment sprites |
| Sentries and swords | Nine clips / 736 frames; orange, no shield, shared resource family | Live 3D rigid mannequins and weapons |
| House, its floors and stairs | 74 isolated images serving 133 independently visible parts, on matching 3D depth surfaces | 3D house with the bounded baked workshop face atlas |
| Outdoor ground/perimeter, Focus and attack warnings, cleared badges and exit markers | Native 3D presentation | Native 3D presentation |
| UI and sound | Existing interface and three generated combat samples | Same |

Collisions, elevation, navigation, room membership, cutaways, accepted actions and damage remain 3D/value-rule systems. Captured surfaces supply appearance and depth; they never supply collision or contacts. The candidate loads house images instead of the workshop atlas. Baked lighting does not imply runtime relighting or dynamic sprite cast shadows. No new art, map or gameplay is introduced.

| Captured family | Frames / instances | Pages | Logical RGBA bytes | MiB |
| --- | --- | --- | ---: | ---: |
| Hero | 416 frames | 3 | 33,482,368 | 31.931 |
| Shared sentry | 736 frames / both guards | 4 | 61,442,048 | 58.596 |
| House | 74 archetypes / 133 instances | 1 | 16,678,912 | 15.906 |
| Total | One resource set per family | 8 | 111,603,328 | 106.433 |

These are measured packed page allocations, not GPU residency or peak process memory. The initial sentry 48 MiB estimate could not fit the full-scale crops, so its bound became 64 MiB while the scene ceiling stayed 112 MiB. The house missed its 8 MiB target, with its actual 15.906 MiB below the 32 MiB bound. [ADR 0030](decisions/0030-scene-sprite-presentation.md) records that trade-off and the remaining validation gates.

## Delivery status

**Current delivered control: TestFlight 0.1.0 (59), source `b6afe348d0fbebef3e4528e041a80baa395b22ed`.** [PR #326](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225) records verified Apple processing, unchanged existing-tester access and exact testing notes. It includes the accepted sealed cutaways and doorway guard fixes, with hero sprites, 3D sentries and the workshop face-texture preview. It does not include this branch's sentry/house sprites.

Earlier build 57 and its phone acceptance remain in [PR #309](https://github.com/RonildoBraga/lauder/pull/309); the [build 56 report](reviews/sprite-depth-testflight-56.md) preserves the preceding depth/motion delivery. Their archives, source records and evidence remain intact. Processing/access, physical acceptance and measured device performance are separate claims.

## Integrated colour correction

The shared hero/workshop +0.63-stop correction and reviewed single-hero icon are integrated in main through [PR #320](https://github.com/RonildoBraga/lauder/pull/320), commit `a6864b6`. [#313](https://github.com/RonildoBraga/lauder/pull/313) is closed as integrated, not independently merged; [#304](https://github.com/RonildoBraga/lauder/issues/304) is closed with the adopted scope recorded. The [colour report](reviews/sprite-colour-calibration.md) and original PR retain their exact-source bake, Simulator and delivery evidence. Integration uploads no new binary, and the original build 57 source/archive remains intact.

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

Movement is camera-relative. Without Focus, Guard holds facing while the hero moves slowly. Focus turns toward the selected enemy at a bounded rate while allowing strafe/retreat/Guard. Sprint temporarily faces travel while retaining the selection. Accepted attacks and dodges commit their direction even if Focus changes. Command priority is **Pause → fresh Focus → Dodge → Guard → Attack**. A fresh Focus consumes simultaneous Attack/Dodge requests while retaining held Guard. A bounded late-recovery buffer can hand off one action; it does not queue an entire combo.

Source/lifecycle changes clear captures and pending actions and require neutral input. Pause freezes actors and timers. Focus survives Pause/interruption; Retry and defeat clear it. Touch capture stays mounted until every finger lifts, including centred-stick contact. Resume never replays suppressed commands. The foreground game stays awake, including Pause; leaving restores the normal idle timer. [Touch controls](touch-controls.md) records capture details.

## Verification status

For [#327](https://github.com/RonildoBraga/lauder/issues/327), fresh captures and page measurements are complete. The hero refresh preserves all page bytes, frames, clips and assembly. The full standard check is running; no candidate-wide test pass, completed Claude review, rendered gameplay acceptance or phone performance result is claimed here.

Run `./scripts/check` for actor/house provenance, image mutations, required Bundle resources, actual Stage assembly parity, shared-resource/independent-instance behaviour, formatting, app build and hosted Swift Testing. Ordinary rendered routes must separately exercise both sentries, doorway exposure, pressure, upstairs/cellar pursuit and sealed cutaways. Verify normal Release startup separately from Debug fixtures. `./apple/scripts/playtest --list` remains the route inventory; normal scenarios drive shared inputs rather than injecting outcomes.

Build 59's delivery evidence and the earlier [workshop](reviews/house-texture-pilot/README.md) / [depth](reviews/sprite-depth-and-motion.md) reports remain attributed to their original sources. Passing older tests, logical page bytes and TestFlight availability do not establish this candidate's visible contact, sustained frame pacing or GPU residency.

## Next gate

Finish the standard check and current-candidate rendered comparisons, record failures and fixes on [#327](https://github.com/RonildoBraga/lauder/issues/327), then request Claude's independent review on the prepared PR before merge or delivery. Preserve the delivered build 59 control. Any subsequent phone build needs its own source-bound checks, signing, Apple processing and existing-tester access verification.

Known limits remain explicit: some hero pose compositions and layered reactions are diagnostic; terrain-aware feet, dynamic sprite lighting/shadows and measured mobile memory/pacing are not established. Low sealed caps can cover the lowest feet or ground cues. The separate [corner attack-range issue #323](https://github.com/RonildoBraga/lauder/issues/323) is not fixed by changing presentation.

The accepted [sealed cutaway decision](decisions/0029-sealed-section-cutaway-pilot.md), [colour report](reviews/sprite-colour-calibration.md), atlas-folder move [#315](https://github.com/RonildoBraga/lauder/issues/315) and [history index](history/README.md) preserve earlier scope and source-bound evidence. The current sprite conversion does not reopen retired bridge/squad mechanics or assign more environments. After review and feedback, choose one small gameplay improvement rather than adding a new system by default.
