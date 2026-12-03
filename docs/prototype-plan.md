# Prototype plan

This plan owns current scope, verification and next gates. The [architecture](architecture.md), [asset pipeline](sprite-asset-pipeline.md) and [ADR 0038](decisions/0038-sprite-only-presentation.md) own responsibilities and rendering decisions.

## Current scope

One hero explores the outdoor site and aligned 20 × 9 metre house footprint across cellar, ground and upper floors. Keep both stairs, realistic openings, the optional service shortcut, free traversal and two persistent pursuing sentries. Recover the cellar package and return to the street exit. The one-use upstairs medical reserve creates an optional recovery choice. The [walkthrough](gameplay-script.md) owns route details.

Keep the existing sword/Guard/Dodge/Focus/stamina/sprint rules, action commitment and attack telegraphs. This rendering migration does not add a party, firearms, new enemies, map expansion, progression, story or detailed artwork.

## Rendering and asset scope

Use one sprite renderer in Debug and Release: hero/equipment, shared sentry appearance and independently visible house parts on capture-matched depth surfaces. Continuous movement and facing are independent of eight-direction image selection. Keep the orthographic 35° pitch / 45° yaw camera. Outdoor terrain, gameplay cues and UI retain their simple presentation.

Blender owns the house, aligned floors/stairs, connected-shell controls, floor inspection Collections, rig/Actions and lighting. Bake static sunset/candle appearance; sample a small baked field for approximate actor colour. Keep existing visibility ownership, sealed interiors, pivots, alpha/depth and animation coverage. The [pipeline](sprite-asset-pipeline.md) owns actual image data and budgets.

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

The [3 December phone check](reviews/sprite-phone-validation.md) directly installed and measured sprite Release source `837eb1b` before the later review fixes. The maintainer confirmed the invited route and smooth feel; the trace stayed near 60 fps and Fair. Hardware shadow controls work on a lit receiver but not on the tested unlit receiver. This is not acceptance of later atlas changes, a cooled Nominal baseline, a new TestFlight upload or a completed production shadow method.

The sprite-only migration [#356](https://github.com/RonildoBraga/lauder/pull/356) merged as `be6a55a`; Claude's final re-review confirms all nine findings fixed. [#357](https://github.com/RonildoBraga/lauder/issues/357)'s follow-ups merged through [#358](https://github.com/RonildoBraga/lauder/pull/358), with [CI #391](https://github.com/RonildoBraga/lauder/actions/runs/47001047128) passing on the exact reviewed tree. The archive's full check on delivered source `415ded5` records 383 Debug and five optimized Release passes, no failures/skips. The [delivery report](reviews/sprite-stabilization-testflight.md) and [migration review](reviews/sprite-only-migration.md) retain source-bound evidence. [#355](https://github.com/RonildoBraga/lauder/issues/355) keeps the unresolved shadow, appearance and sustained-performance criteria.

The isolated shadow study rejected an occlusion-material overlay because it changed floor pixels without a caster. Initial grounding controls had no positive result. A later near-contact fixture produces a thin floor shadow with a lit receiver in both camera types, but none on its unlit receiver; the phone reproduces that material distinction. Additional Simulator emissive-receiver and unlit-caster controls establish no production-compatible shadow method; see the [shadow follow-up](reviews/sprite-only-migration.md#near-contact-shadow-follow-up).

The native runtime/comparison paths are removed in this change. The maintainer also specifically approved the retired room source and the three unused canonical candle-pilot objects; these are removed while preserving actual house geometry, floor inspection presets, animation sources and the production lighting rig. The open artist document and unrelated audio work remain untouched. The [migration review](reviews/sprite-only-migration.md) records the removal controls and verification.

## Next gate

The authorized stabilization and TestFlight delivery are complete. Keep the current palette for human review: documentation corrections and delivery do not imply colour acceptance. The bounded Simulator study finds emissive PBR casting on a lit reference, but none of nine base-receiver light settings preserves all baked colours within the predeclared tolerance; [details](reviews/sprite-only-migration.md#bounded-material-follow-up) remain experimental. No production material replacement, decal or native fallback was adopted.

Use build 61 for the next human check of stone/cutaway readability, both stairs, controls, recovery choice and longer-session comfort. Preserve supported-device shadow and sustained-performance gaps rather than substituting Simulator timing or TestFlight availability.

[#343](https://github.com/RonildoBraga/lauder/issues/343) keeps the upstairs route's human meaningful-choice feedback separate. Build 61 contains the upstairs-recovery change; the earlier build 60 does not. [#330](https://github.com/RonildoBraga/lauder/issues/330) and its draft audio comparisons are separate work, not implicitly adopted or closed by this migration. [#346](https://github.com/RonildoBraga/lauder/issues/346) is closed as superseded/not planned; its unverified performance concern continues in #355 without claiming a thermal fix. Close related implementation issues only after their actual completion is verified.
