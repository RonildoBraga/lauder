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

Latest delivered internal TestFlight preview: **0.1.0 (60)**, source `4444ec09e4a96643a4231aa8e2de08268b1ffe2d`, with the earlier native sunset/candle presentation. Apple processing and existing tester access are verified in the [delivery report](reviews/house-shell-testflight.md). The maintainer reported that it worked; this is not a sustained performance measurement.

The previous house stack merged through [#351](https://github.com/RonildoBraga/lauder/pull/351) (`fe92800`), followed by Claude's status/CI update [#352](https://github.com/RonildoBraga/lauder/pull/352) (`b807bd9`). The house stack's later gameplay changes and this sprite-only migration must not be attributed to build 60. **Relayed maintainer decision:** “No need to build 61” (project chat, 2 December 2026; [recorded relay](https://github.com/RonildoBraga/lauder/pull/352#issuecomment-7341699411)). Build 61 was cancelled before archive/upload. No new TestFlight delivery is claimed here.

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

The sprite-only migration [#356](https://github.com/RonildoBraga/lauder/pull/356) merged as `be6a55a` after CI #389 and GitGuardian passed on its exact tree. Claude's final re-review confirms all nine findings fixed and no merge blocker. The [migration review](reviews/sprite-only-migration.md) records the production totals, approved cleanup, genuine section-colour recapture and findings addressed. Local full checks on `083084c` pass 383 Debug and five optimized Release tests, with no failures/skips and all 204 checked inputs unchanged. [#357](https://github.com/RonildoBraga/lauder/issues/357) records the small wording/decision-attribution and early layout-binding follow-up; [#355](https://github.com/RonildoBraga/lauder/issues/355) retains production-shadow and sustained-performance evidence.

The isolated shadow study rejected an occlusion-material overlay because it changed floor pixels without a caster. Initial grounding controls had no positive result. A later near-contact fixture produces a thin floor shadow with a lit receiver in both camera types, but none on its unlit receiver; the phone reproduces that material distinction. Additional Simulator emissive-receiver and unlit-caster controls establish no production-compatible shadow method; see the [shadow follow-up](reviews/sprite-only-migration.md#near-contact-shadow-follow-up).

The native runtime/comparison paths are removed in this change. The maintainer also specifically approved the retired room source and the three unused canonical candle-pilot objects; these are removed while preserving actual house geometry, floor inspection presets, animation sources and the production lighting rig. The open artist document and unrelated audio work remain untouched. The [migration review](reviews/sprite-only-migration.md) records the removal controls and verification.

## Next gate

The maintainer approved the stabilization recommendation with “proceed” (project chat, 3 December 2026): address #357, run the two bounded Simulator shadow controls proposed by Claude, then deliver a sprite-based TestFlight build. Apple discovery selected unused 0.1.0 (61); this is a new authorised delivery, distinct from the earlier cancelled attempt. Keep the current palette for human review; the wording correction does not imply colour acceptance. Strict producer changes require a genuine house recapture even when pixels are expected to match. Finish source review/checks before archive, and verify Apple processing and existing tester access after upload. Simulator controls do not authorise an unreviewed production material, decal or native fallback.

[#343](https://github.com/RonildoBraga/lauder/issues/343) keeps the upstairs route's human meaningful-choice feedback separate. That playtest needs a build containing the later upstairs-recovery change, which build 60 does not include. [#330](https://github.com/RonildoBraga/lauder/issues/330) and its draft audio comparisons are separate work, not implicitly adopted or closed by this migration. [#346](https://github.com/RonildoBraga/lauder/issues/346) is closed as superseded/not planned; its unverified performance concern continues in #355 without claiming a thermal fix. Close related implementation issues only after their actual completion is verified.
