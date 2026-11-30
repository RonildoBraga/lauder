# Lauder — current prototype plan

**Updated:** 30 November 2026. This plan describes the single-hero outdoor/house prototype. The [chronological record through build 57](history/prototype-plan-through-build-57.md) preserves earlier source/build receipts and superseded “in progress” gates. The [bridge checkpoint](milestones/bridge-prototype.md) preserves the retired project separately.

## Current scope

One anonymous hero explores around one house and its ground, upper and cellar floors. Recover the cellar package and bring it to the southwest street exit. Two persistent sentries can pursue and attack independently through doors and stairs. Routes remain open during combat; neither killing both enemies nor visiting upstairs is required to finish.

Sword, held directional Guard, Dodge, Focus, sprint and stamina form the combat/travel loop. A warned committed thrust and a broad sweep create different defensive choices. Normal successful hits cause damage; there is no compulsory character-switch/weak-point chain. The optional upstairs control or inside latch opens the service shortcut. Death Retry retains that shortcut but resets encounters, package and medicine; Pause Restart resets everything.

The [walkthrough](gameplay-script.md) records the player experience. [ADR 0022](decisions/0022-single-hero-graybox-duel.md), [0023](decisions/0023-basic-rig-dungeon-prototype.md) and [0024](decisions/0024-outdoor-house-prototype.md) record the reset and subsequent house extension. The earlier bridge, party switching, firearms, grenades and companion tactics are historical designs, not active systems. No settled campaign identity, inventory/progression framework, extra buildings or new art production is assigned by this plan.

## Rendering and asset scope

The fixed camera uses orthographic projection, 35° downward pitch and 45° yaw. Debug retains the 3D control; `--sprite-pilot --house-textures` selects the current combined comparison. Release preview 57 loads that candidate by default.

| Element | Current presentation | Authority |
| --- | --- | --- |
| Hero, sword and shield | Shared baked colour/alpha, six clips / 416 frames / three pages, with capture-matched depth geometry | Existing accepted pose/action phase; no second gameplay clock |
| Enemies | 3D rigid mannequin proxies | Persistent combat state and checked body poses |
| House, stairs and outdoors | Existing 3D geometry and cutaways; workshop pilot has one baked texture page | Swift layout/presentation geometry; textures cannot change collision |
| Collision, stairs, floors, Focus and damage | Plain Swift rules and spatial state | No sprite or material authority |
| Warnings, HUD and sound | Existing 3D cues, SwiftUI and three generated samples | Resolved state/events |

The colour-preview hero pages use 33,482,368 logical RGBA bytes (31.93 MiB), leaving 72,064 bytes under the fixed 32 MiB cap; the previous build 57 uses 31.85 MiB. The workshop adds 3,769,920 logical RGBA bytes across 26 pieces / 156 face charts. These are decoded pixel budgets, not measured GPU residency. [ADR 0026](decisions/0026-capture-matched-sprite-depth.md), [ADR 0027](decisions/0027-workshop-texture-pilot.md) and the [pipeline](sprite-asset-pipeline.md) define ownership and remaining visual limits.

## Delivery status

**Phone preview 0.1.0 (57), source `1eb930eb4e2048b458c90ca0618cad3ac69ae76c`:** [PR #309](https://github.com/RonildoBraga/lauder/pull/309) enables the workshop in Release, originally stacked on [#308](https://github.com/RonildoBraga/lauder/pull/308) comparison. The source-bound [preview contract](reviews/house-texture-phone-preview.md) remains frozen; final CI, processing, notes and audit receipts are posted on the PR and [#306](https://github.com/RonildoBraga/lauder/issues/306).

The build is installed and launched on the baseline iPhone, and the maintainer reports “it worked”. Apple processing is COMPLETE/VALID with unchanged existing internal-tester access verified. The direct install updated the existing app without uninstalling or changing saved Documents/preferences. This is positive gameplay feedback, not measured phone frame pacing or complete physical-control acceptance. The integration preserves the original source branches, signed archives and the [build 56 delivery report](reviews/sprite-depth-testflight-56.md); it does not replace either delivered binary.

Build 56 is the previous sprite/depth comparison; build 54 is the older fully 3D control. Older delivery statements remain in the dated [history](history/prototype-plan-through-build-57.md), not interleaved with current instructions.

## Colour preview preparation

The maintainer assigns the +0.63-stop shared hero/workshop correction and a reviewed phone build in [#304](https://github.com/RonildoBraga/lauder/issues/304#issuecomment-7264739840). Lauder-specific discovery identifies unused candidate **0.1.0 (58)**; the reservation is refreshed before archive/upload. The [colour report](reviews/sprite-colour-calibration.md) owns the source-bound bake/Simulator evidence. Source review, exact-head CI, archive-bound checking/signing, one upload, Apple processing, existing-tester access and exact notes remain delivery gates. No new binary or colour acceptance is claimed by preparation. The original build 57 source/archive remains intact.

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

The unchanged build57 preview passes its complete archive-bound standard check, exact-head [Check313](https://github.com/RonildoBraga/lauder/actions/runs/46319691529), hosted source review, signed archive/resource/symbol verification and independent pre-upload integrity audit. Actual no-argument Release Simulator startup shows the sprite hero, world and successful baked-workshop banner; Debug-only comparison/probe controls are excluded.

All ten ordinary routes pass for the parent workshop candidate. Three fresh build57 smoke routes (`outdoor-defence`, `outdoor-pursuit`, `outdoor-pressure`) also pass, covering defence, cross-floor pursuit and two-enemy pressure/Retry. The [workshop report](reviews/house-texture-pilot/README.md) retains paired static images and measured texture scope; the [depth/motion report](reviews/sprite-depth-and-motion.md) retains registration/depth results and limitations. Static images and scripted Simulator success are not sustained phone performance evidence.

`./scripts/check` is the standard gate for Swift changes. `./apple/scripts/playtest --list` is the authoritative scenario inventory; with no names, the runner executes the complete current set. It drives ordinary input rather than injecting damage, progress or outcome. Use fresh ignored output directories so evidence is not overwritten. [CONTRIBUTING.md](../CONTRIBUTING.md#validation) describes the toolchain and commands.

## Next gate

**Assigned sealed cutaway pilot — [#318](https://github.com/RonildoBraga/lauder/issues/318).** The maintainer assigns the existing house, one tall greybox section and a narrow passage, incorporating Claude’s review. Stable body-box detection and clear-time holds select opaque capped section reductions; room eligibility remains spatial and independent. Existing camera, controls, collision and canonical asset payloads remain. Authoritative sealed-space combat eligibility prevents concealed attacks while preserving alerted identity, health and pursuit. [ADR 0029](decisions/0029-sealed-section-cutaway-pilot.md) records the boundaries. Final standard checks, static comparisons, ordinary Simulator routes and exact-source Claude review are required before considering any merge or delivery. The closed silhouette experiment #319 is not the candidate. Phone/TestFlight are unchanged.

**In review — exterior cutaways ([#316](https://github.com/RonildoBraga/lauder/issues/316), [PR #317](https://github.com/RonildoBraga/lauder/pull/317)).** Cable preview 58.1 exposed a missed regression while pushing the stick against the east wall: animated anatomical bounds still triggered repeated fades. The follow-up uses stable hero torso/head anchors outdoors and retains full silhouette/threat protection indoors. Genuine hero-obscuring architecture, doorway hysteresis, stairs and collision retain their roles; perimeter walls never cut. The `outdoor-wall-contact` route exercises held inward input, actual camera-forward input, releases, walking and running while checking full opacity every frame. Native coverage includes real collision contact, pose variation and indoor-pursuer isolation. The obsolete anatomical-point cache is removed. Final source, checks, review and any separately authorised phone delivery are recorded on the PR; TestFlight build 58 is unchanged.

The [cleanup #310](https://github.com/RonildoBraga/lauder/issues/310) removes misleading active-project references and moves test-only projection helpers out of runtime. Claude's actual [review](https://github.com/RonildoBraga/lauder/pull/311#issuecomment-7264698643) finds no blocker. Integration under [#306](https://github.com/RonildoBraga/lauder/issues/306#issuecomment-7264739514) preserves working gameplay, authored sources, licences, checkpoint tags and release evidence; integration status and the resulting main commit are recorded on those issues.

The existing visual/performance work remains bounded:

- [#306](https://github.com/RonildoBraga/lauder/issues/306): workshop comparison and review, without converting the whole environment.
- [#304](https://github.com/RonildoBraga/lauder/issues/304): sprite/world colour calibration; no blanket colour-match claim.
- [#280](https://github.com/RonildoBraga/lauder/issues/280): completed P2 presenter scope; remaining quality gates are consolidated in #281.
- [#281](https://github.com/RonildoBraga/lauder/issues/281): closed after Claude's build 57 phone recording and maintainer adoption, with reported thermal/startup-residency limits. Known unbaked poses, terrain-aware feet and future clip-budget decisions remain documented limitations, not implemented features. The new colour source is not measured by that older trace.

The maintainer has separately assigned [#304's +0.63-stop hero/workshop correction](https://github.com/RonildoBraga/lauder/issues/304#issuecomment-7264739840) and a reviewed phone preview. Claude's separately authorized and reviewed single-hero icon (#314) is included in this preview without changing gameplay or the atlases. The later authorized atlas-folder move is a separate post-build-58 task; it is not mixed into the colour correction. Colour acceptance and physical measurements remain separate from delivery. Other rooms and the atlas budget stay unchanged.

After that bounded work and review, choose one small gameplay question from player feedback before adding systems: does the optional shortcut give exploration enough purpose, and is the risk/reward of the cellar return clear? Further environments, art, streaming and combat expansion require an agreed task, not this plan's existence.
