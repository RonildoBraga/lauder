# ADR 0025 — proposed hybrid sprite experiment over the existing 3D game

**Date:** 29 November 2026. **Updated:** 30 November 2026. **Status:** bounded sprite phone preview delivered as TestFlight 0.1.0 (55); full visual/performance adoption remains unaccepted.
**Tracking:** [review #277](https://github.com/RonildoBraga/lauder/issues/277).
**Decision owner:** maintainer, after independent review and experiment evidence.

## Current assignment — bounded phone preview

On 30 November 2026 the maintainer instructed **“lets keep the sprite approach and deploy to my phone”** (project chat; no public permalink). This chooses sprites and assigns Release/TestFlight delivery of the existing bounded hero/equipment candidate in [PR #301](https://github.com/RonildoBraga/lauder/pull/301). The [delivery record](../reviews/sprite-phone-preview.md) binds version 0.1.0 (55) to frozen source 2fb6d1afe691021b09d3f343a647089f447d8fc4. Source checks, exact-source CI, reviewed Debug routes and archive integrity pass. Successful Apple processing, valid/unexpired internal beta state, exact en-AU testing-note readback and unchanged existing-tester access are verified; the final integrity audit passes 502 assertions.

This is an unmerged review-branch preview; main and build 54 remain the 3D comparison. Only the hero plus baked sword/shield become sprites. Enemies/environment/warnings, input, collision, stairs and combat timing stay 3D/rule-owned. Three clips cover idle/run/slash; other poses remain labelled approximations, with Dodge selecting diagnostic idle rather than slash. Startup failure blocks play without a silent fallback. Debug retains the 3D control and calibration; fixture/fault/trace code stays outside Release.

The original floor/weapon-depth gate still failed and colour matching remains unaccepted. Phone delivery is a preview of those disclosed limitations, not approval for depth offsets, shaders, new art or a generic rendering framework. Actual Release startup is observed, but interactive Release Guard/combat and physical controls/performance remain unverified. [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281) retain the remaining gates. The historical sections below preserve their original scope and failed results; this instruction supersedes their earlier direction/phone pause.

## Context

The maintainer wants a nostalgic isometric aesthetic without requiring pixel art: Blender-authored characters/animations rendered as directional sprites in the existing 3D RealityKit world. They explicitly requested research, reusable pipeline planning, GitHub tasks and Claude's challenge before significant changes.

Build 52 remains the control. Its orthographic 35° pitch/45° yaw camera, continuous combat, flat swept collision, explicit stairs and floor/cutaway rules already provide reusable foundations. Current animation also composes gait, Guard, reactions and separate weapons; raw Action sheets are not a complete equivalent.

The [research and implementation proposal](../research/hybrid-sprite-rendering-proposal.md) records source evidence, primary references, memory arithmetic and acceptance gates. No sprite performance or shadow solution is claimed verified.

## Proposed decision

Authorise no production replacement yet. Seek approval for a small comparison in the same house using the existing mannequin:

1. Preserve the current 3D control and compare restrained stylised 3D/stepped poses.
2. Freeze a matched camera/scale/coordinate contract, then bake a limited colour/alpha sprite set headlessly from saved Blender sources.
3. Try a small world-space sprite presenter at DuelStage's existing presentation seam, using shared page textures/UVs and existing resolved phase/displacement.
4. Validate depth/occlusion, weapon/contact honesty, composed-state coverage and measured phone cost before adoption.

Claude reviewed the proposal with no blocker in [#277](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813). The maintainer then explicitly assigned P0 after addressing that feedback. P0 freezes the selected 35° camera and compares continuous 3D with eight drawn headings/12 Hz held base poses, keeping continuous props/live grip fitting and the same house/materials/lights. It does not change the production camera or assign art, phone delivery or merge. The [review disposition](../research/hybrid-sprite-rendering-proposal.md#claude-review-disposition-before-p0-implementation) records later upright-card, no-mip, per-clip-canvas and colour choices as proposals.

Claude subsequently recorded a [relayed maintainer approval of the bounded P0–P2 pilot](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251169768), quoting “Approve it” from the separate maintainer session (no public permalink). This is distinct from reviewer advice. Current work starts with P0; later stages depend on passing its gates and each keeps a separate PR/review. A failed gate stops dependent work. New art, merge, phone and TestFlight remain outside the pilot.

## Alternatives and trade-offs

| Option | Strength | Cost / limitation |
| --- | --- | --- |
| Stylised 3D with controlled camera/shading/pose sampling | Existing depth, equipment fitting and lighting; least new asset machinery | May not deliver the desired pre-rendered appearance; needs an honest visual comparison. |
| Colour/alpha sprites on world-space cards | Established 3D-authoring workflow; direct artistic control of each frame | Plane depth, directional/contact mismatch, memory, alpha cost and variant coverage. |
| Sprites plus normal/depth passes and shadow proxies | Potentially stronger lighting/volume illusion | More data and shader/API complexity; not the initial recommendation. |
| Switch to a traditional 2D engine or layered 2D overlay | Conventional sprite tools | Rebuilds or duplicates the 3D elevation/collision/visibility integration the maintainer wants to retain; reject for this study. |

## Boundaries

- Keep Swift/RealityKit, one game world and the authoritative rule clock. No SpriteKit layer, RCP workflow, custom engine or new dependency is selected.
- Continuous movement/facing, accepted attack direction/contact, stamina, collisions, stairs, input and lifecycle remain unchanged. Eight-direction selection is visual only.
- Blender remains source for model/animation assets; DungeonLayout remains source for current world geometry. Render saved sources in a background scratch process without saving the open artist scene.
- Start with standard material/UV/opacity APIs and fixed matching lighting. An unlit card does not receive dynamic lighting/shadows, and a flat card does not regain depth through draw ordering. A shadow-only proxy and per-pixel depth are unproven, deferred branches.
- Keep fixed world scale/foot pivot, bounded atlas pages and explicit capture metadata. Reuse provenance/contracts/CI/resource audits; load pages once rather than uploading images per frame.
- Capture in place, rejecting or explicitly normalising horizontal root travel while retaining vertical body motion. Gameplay remains the sole owner of world displacement.
- A few idle/walk frames are not full combat acceptance. Guard/reaction composition and the eight-direction versus continuous weapon/grip/contact conflict are early stop gates.

## Consequences

Gameplay and delivery foundations can be reused, and rejected experiments can be removed without losing the current game. Artist iteration could become repeatable without baking game logic into images.

The hybrid may increase texture residency, alpha overdraw, render time and equipment/pose combinations. It sacrifices real limb depth and straightforward character lighting/shadows. If achieving consistency requires extensive variants or custom rendering, retain stylised 3D rather than weakening gameplay or expanding the framework.

The mannequin comparison establishes technical feasibility, not the eventual art's charm. A separately approved representative appearance sample, shared across the compared renderers, is needed before an aesthetic adoption decision. No new production art is assigned by this proposal.

## Proposed work and review gates

- [x] Maintainer assigns P0 after Claude independently challenges the proposal in [#277](https://github.com/RonildoBraga/lauder/issues/277).
- [x] Maintainer assigned [P0 camera/3D comparison #278](https://github.com/RonildoBraga/lauder/issues/278).
- [ ] After prior gates pass, implement the relayed bounded pilot’s [P1 bake/metadata #279](https://github.com/RonildoBraga/lauder/issues/279), then [P2 presentation #280](https://github.com/RonildoBraga/lauder/issues/280).
- [ ] Use [P3 phone/decision #281](https://github.com/RonildoBraga/lauder/issues/281) for measured adoption evidence, with Codex/Claude cross-review of code and results.

Proposed phone targets/budgets in the research document are limits to agree, not measured achievements. No camera default, art replacement, source deletion, merge or TestFlight release follows automatically from this record.


## P0 evidence and stop

[PR #283 / measured results](../reviews/p0-visual-comparison/README.md) implements the assigned Debug comparison at source e13a12f. Regression checks, Release build and 14 rendered routes pass, but actual stepped weapon-hand separation reaches about 0.252 m while control right-hand fitting is effectively exact. The control also has a smaller left-hand residual, reported separately. Stop dependent P1/P2 work and request Claude’s source/evidence review. Preserve the continuous production presentation. A revised pose-only comparison or later baked-equipment treatment needs an agreed gate disposition; no further variant or adoption is implemented here.


## Assigned pose-only follow-up

The maintainer then explicitly assigned stepped poses with continuous facing and phone delivery. [PR #284 / measured delivery](../reviews/p0-continuous-facing/README.md) refines this to held idle/locomotion and continuous facing/contact actions, after all-pose holds still failed reach without heading snapping. Exact-source checks/CI and 14 rendered routes pass; actual weapon-hand contact matches the continuous control, with the inherited shield residual separately reported. Release mode is visibly verified and internal TestFlight 0.1.0 (53) is available to the unchanged testers. Main and the previous build remain preserved. This is a bounded preview, not sprite/art adoption or measured phone acceptance. P1/P2 remain paused pending evaluation of this simpler option.

## Explicit P1 resumption and bounded capture refinement

After successful build 54 testing, the maintainer directly answered “Resume the sprite pilot” (project chat, 29 November 2026; no public permalink). P1 resumes in [#279](https://github.com/RonildoBraga/lauder/issues/279), retaining separate P1/P2 PRs and reviews plus stop gates. This does not assign production art/adoption or P3 phone measurements/releases. The historical P0 results and reasons for its earlier stop above remain intact.

The [P1 packing disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) uses a fixed pose-union canvas per clip+heading, with common world scale/ground origin and explicit pivots. The original all-heading union exceeded 32 MiB with the actual continuously present sword. The 24 fixed groups retain all 208 frames at the 128 tier; no per-frame fit, trimming, rotation, lower sample cadence or resolution is substituted. Numeric capture gates precede actual card registration, heading-transition continuity, colour/contact/occlusion and measured residency in P2. [P1 evidence](../reviews/p1-sprite-bake.md) distinguishes performed work from pending gates.

## Bounded pilot outcome

The resumed P1 pipeline is merged in PR #298, with a focused semantic-provenance follow-up. The [P2 evidence](../reviews/p2-sprite-presenter.md) records 225 actual lossless captures and source-bound validation of the unmerged Debug candidate at `1c30b46`. Selected-frame registration and source-colour restoration pass, but opaque pixels intersect the floor in 200/208 poses. A large fixed depth offset is not adopted; it would not restore weapon volume and can misorder scenery or actors. Colour matching and ordinary sprite gameplay/phone gates remain unaccepted. Default/main rendering remains 3D. Further depth research requires maintainer direction rather than silent expansion to a shader/asset framework.
