# Lauder

An open-source Apple game exploring deliberate close combat in a fully 3D world.

## Current prototype

**Assigned visual experiment — one-room house textures, [#306](https://github.com/RonildoBraga/lauder/issues/306).** Compare Blender-baked textures on the workshop's existing 3D surfaces and upstairs stair with today's live-lit control. Gameplay, collision, cutaways and the current hero stay unchanged; the default and Release world remain live-lit. [ADR 0027](docs/decisions/0027-workshop-texture-pilot.md) records the bounded scope, one-way source ownership and validation gates. This task does not assign a new release or wider environment conversion.

**Current release preparation — 0.1.0 (56), not yet available.** The maintainer explicitly assigns checking Claude’s feedback/CI, merging [PR #305](https://github.com/RonildoBraga/lauder/pull/305) and delivering the updated build through TestFlight. Read-only Apple discovery identifies Lauder’s own app and unused candidate build 56; existing tester groups already distribute builds automatically. [The preparation gates](docs/prototype-plan.md#internal-testflight-build-56--preparation) keep source checks, signing/archive, upload, Apple processing and tester-access verification pending. The earlier sprite runtime is integrated into main by [#301](https://github.com/RonildoBraga/lauder/pull/301), merge `21c55a2`; #305 is being prepared against main. Build 55 below remains the latest verified available delivery.

**Sprite TestFlight preview 0.1.0 (55) is available to the existing testers.** [PR #301](https://github.com/RonildoBraga/lauder/pull/301) freezes its source at **2fb6d1afe691021b09d3f343a647089f447d8fc4**. Source checks, exact-source CI/reviews, all ten ordinary Debug Simulator routes, signing and archive-integrity checks pass. Apple processing, valid internal-beta status, exact en-AU testing notes and unchanged existing-tester access are verified in the [delivery record](docs/reviews/sprite-phone-preview.md). The maintainer reports **“It worked”**; that is positive gameplay feedback, not measured phone performance or exhaustive control evidence. That archive remains the source-bound review-branch delivery; its earlier runtime has since been integrated into main by #301 (`21c55a2`). Build 54 remains the older 3D comparison.

**Current work — floor depth and missing sprite poses, [#303 / PR #305](https://github.com/RonildoBraga/lauder/pull/305), implemented and locally verified.** Capture-matched depth geometry replaces the flat hero card while retaining baked colour/alpha and the existing 3D world. The fresh six-clip capture has **416 frames** at unchanged scale in three pages, **31.85 MiB**, below the fixed **32 MiB logical RGBA** cap. The full check and 750 paused comparison captures pass on source `af2be21`; all ten ordinary sprite routes and actual default Release startup pass on `2721620`. [Evidence and limitations](docs/reviews/sprite-depth-and-motion.md) preserve the effective original-flat-card depth negative and distinguish flat-storey depth from unproven terrain-aware feet. Current integration checks/CI, merge, archive/upload and physical acceptance remain pending. No Claude implementation approval is inferred; his earlier alternative has a reasoned response. Moving Guard composition and other unbaked states stay diagnostic. The maintainer now assigns merge and internal TestFlight delivery; neither is claimed complete for this follow-up. Only the hero plus baked sword/shield use sprites; enemies, environment, warnings and authoritative gameplay remain 3D/rule-owned.

**TestFlight 0.1.0 (54) is available** to the existing Lauder testers from merged main source `a1145b8`. Open **TestFlight → Lauder → Update**. [PR #294](https://github.com/RonildoBraga/lauder/pull/294) keeps stairs and paths open during combat; two persistent guards can follow between floors and attack together. Landing threats, warnings and supporting floors remain visible through stair crossings. Checks, reviews and all ten Simulator routes pass; [the delivery record](docs/prototype-plan.md#internal-testflight-build-54) verifies signing/audits, completed Apple processing, exact testing notes and unchanged tester access. The maintainer tested it and reported it worked; this is positive gameplay feedback, not measured phone-performance or exhaustive control evidence. World rendering remains fully 3D.

**Post-test follow-up:** seven completed prototype/review trackers are closed with their evidence. [PR #297](https://github.com/RonildoBraga/lauder/pull/297) fixes the two-guard landing deadlock on main; [P1 #279 / PR #298](https://github.com/RonildoBraga/lauder/pull/298) establishes the bounded bake pipeline. A focused provenance follow-up passes the full check and guards actual Stage pose, model membership, visibility, geometry and material state instead of invalidating images for unrelated gameplay comments. [P2 #299](https://github.com/RonildoBraga/lauder/pull/299) is closed without merge as superseded by #301; its source and evidence remain preserved. All 225 selected-frame captures pass registration/negative controls, but the upright card clips feet/weapons into 3D floors. [Results and images](docs/reviews/p2-sprite-presenter.md) retain that failed depth gate and unaccepted colour match. The newer assignments above supersede the earlier direction pause; [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281) retain broader visual and physical acceptance gates.

Earlier delivery records below describe their source and review state at the time; they do not override the integrated status above.

**TestFlight 0.1.0 (53) — stepped-travel preview delivered:** open **TestFlight → Lauder → Update**. Idle/locomotion use held poses while facing, attacks, Guard, Dodge and reactions stay smooth. The full check, exact-source CI and all 14 Simulator routes pass; contact matches the continuous control. [Comparison and delivery proof](docs/reviews/p0-continuous-facing/README.md) record the actual Release label, signing/audits, completed Apple processing, exact notes and unchanged tester access. Source is `6fa555b`; main/the stack remain unmerged. Physical comfort, performance and visual preference await feedback. Build 52 remains the earlier control.

**Earlier P0 comparison — snapped candidate rejected:** [PR #283](https://github.com/RonildoBraga/lauder/pull/283) compared the continuous control with eight drawn headings / 12 Hz held base poses in the existing house, after addressing [Claude’s proposal review](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813). Its full check, Release build and all 14 rendered routes passed their regression assertions, but the candidate added a measured 25 cm weapon-hand separation. [Results and captures](docs/reviews/p0-visual-comparison/README.md) distinguish that visual failure from unchanged gameplay and the control’s smaller shield residual. Build53 above is the later pose-only refinement; P1/P2 remain paused and no sprite implementation or merge is implied.

**TestFlight 0.1.0 (52) is available** to the existing Lauder testers from frozen source `06bf5d7`. Open **TestFlight → Lauder → Update**. Recover the cellar package and bring it outside; after clearing the workshop, the optional upstairs control opens a rear route that avoids the living-room guard. Death Retry keeps that earned door, while the package and independent medical reserve reset. The [delivery record](docs/prototype-plan.md#internal-testflight-build-52--available) verifies source CI/checks, signing/symbols, independent audits, Apple processing, exact notes and unchanged tester access. Physical mission controls/performance and enjoyment remain unverified; main and the stack remain unmerged.

**Previous committed-thrust TestFlight 0.1.0 (51) remains available** to the existing Lauder testers from frozen source `ad30e76`. It delivers the reviewed committed thrust. The sentry now lunges along its accepted direction and leaves a recovery opening; sidestep, Guard or time a Dodge rather than relying on a late straight backpedal. The [delivery record](docs/prototype-plan.md#internal-testflight-build-51--available) covers exact-source CI/checks, signing/symbols, independent audits, successful Apple processing, exact notes and unchanged tester access. This release retains the previous house objectives; the separate cellar mission below is not in build 51. After the build 51 delivery and mission handoff, the maintainer reported “I tested and looks good, proceed with what is next”. The tested build and device were not specified; this positive feedback is not exhaustive control or measured phone-performance proof. Main and the stack remain unmerged.

**TestFlight 0.1.0 (50) is available** to the existing Lauder testers from frozen source `c2ba0bb`. Open **TestFlight → Lauder → Update**. This preview adds sprinting, two outdoor routes and one house with ground/upper/cellar levels, continuous stairs and automatic roof/wall cutaways. It includes the compact HUD, readable outcome actions and dim cellar context. The [delivery record](docs/prototype-plan.md#internal-testflight-build-50--available) covers source CI/checks, signing/symbols, independent audits, Apple processing, exact testing notes and unchanged existing-tester access. Phone controls/performance and enjoyment await your feedback; main and the stack remain unmerged.

**Cellar mission — delivered in build 52, reviewer reply requested:** [issue #272](https://github.com/RonildoBraga/lauder/issues/272) assigns a concrete exploration loop in the same house: recover the cellar package and bring it outside. After clearing the workshop, the optional upstairs control opens a quieter rear service route; only that shortcut survives death Retry. Package recovery and medical healing remain independent. [PR #274](https://github.com/RonildoBraga/lauder/pull/274) passes the full standard check and all seven fresh rendered routes on source `04cd61e`; [inspected views and results](docs/reviews/cellar-mission/README.md) show the optional control and separate medical/package states. [Check 263](https://github.com/RonildoBraga/lauder/actions/runs/46218511681) passes on documentation checkpoint `93328d4`, whose application, tests, tooling and resources match verified `04cd61e`. Independent and hosted source reviews found no blocker. Claude’s mission review remains requested, not yet completed. Build 52 delivers the mission; build 51 retains its previous house objectives and no merge occurred. The [walkthrough](docs/gameplay-script.md) describes the player choices.

**Committed thrust prototype — reviewed and delivered in build 51:** [issue #270](https://github.com/RonildoBraga/lauder/issues/270) assigns a bounded lunge to the existing sentry thrust. It keeps accepted direction, visible preparation and recovery, shared collision/contact and the current controls. [PR #271](https://github.com/RonildoBraga/lauder/pull/271) passes the full local check and all six recorded Simulator routes on source `e6055db`; [actual review frames](docs/reviews/committed-thrust/README.md) show preparation, travel and a manual counter. [Claude’s actual review](https://github.com/RonildoBraga/lauder/pull/271#issuecomment-7249591290) finds no blocker, and current-source CI passes. The review clarifies that walking backwards is unreliable against the thrust at ordinary reaction times; use the tested sidestep, Guard or timed Dodge responses. It is now delivered in build 51; build 50 remains the earlier comparison.

**Outdoor/house implementation and review:** [issue #263](https://github.com/RonildoBraga/lauder/issues/263) tracks the maintainer-assigned sprint, compact outdoor routes, one house with upstairs/cellar and automatic camera cutaways. [ADR 0024](docs/decisions/0024-outdoor-house-prototype.md) records scope, ownership and verification gates. The complete local check and five recorded Simulator routes pass on source `83fdcdd`; [results and review limits](docs/prototype-plan.md#verified-implementation-and-simulator-evidence) are recorded in the plan. Application-source CI and Claude’s independent five-route core review pass. [PR #267](https://github.com/RonildoBraga/lauder/pull/267) addresses his three readability findings with a full local check and five fresh routes passing on `a4954e3`; [actual comparison captures](docs/reviews/outdoor-readability/README.md) are ready for his recheck in [#266](https://github.com/RonildoBraga/lauder/issues/266). Build 50 now delivers this slice; Claude’s final non-blocking readability recheck remains requested.

**Previous dungeon TestFlight 0.1.0 (49) remains available** to the existing testers from reviewed source `84747be`. Open **TestFlight → Lauder → Update**. It includes the animated basic-rig dungeon, restored reachable wind-up cues, clearer focused corner spacing and the Pause-menu build label. The full check, source CI, four recorded routes, signing/resource audits, Apple processing, exact testing notes and existing-tester access are verified in the [delivery record](docs/prototype-plan.md#internal-testflight-build-49--available). The [issue triage](docs/reviews/dungeon-preview-issue-triage.md) distinguishes implemented fixes from proposals retired for this preview. Physical controls/performance and whether the game is fun await your feedback; main and the stack remain unmerged.

**Dungeon prototype implemented:** [PR #255](https://github.com/RonildoBraga/lauder/pull/255), tracked by [issue #243](https://github.com/RonildoBraga/lauder/issues/243), adds a basic 17-bone mannequin and connected corridor/room route after build 48's negative gameplay feedback. The full check and all four recorded Simulator routes pass on source 577d110. Claude's [base-dungeon review](https://github.com/RonildoBraga/lauder/pull/255#issuecomment-7245831901) is complete; human playtest remains pending. The external character mesh and detailed hands are excluded; [ADR 0023](docs/decisions/0023-basic-rig-dungeon-prototype.md) records scope/reset rules and the [current plan](docs/prototype-plan.md#basic-rig-dungeon--review-and-playtest-pending) records exact results/limits.

The maintainer approved the first Eitr-inspired gameplay experiment on 28 November 2026. [Issue #236](https://github.com/RonildoBraga/lauder/issues/236) tracks implementation and validation: one hero, sword, directional shield, dodge and stamina against one enemy with a sweep and thrust. The scene uses plain geometry; the hero has no settled story identity.

The earlier duel is implemented in [PR #237](https://github.com/RonildoBraga/lauder/pull/237), with the complete local check and all three rendered Simulator routes passing on the recorded source. It replaces the active bridge/squad/shooting loop. The old project remains available through the [bridge checkpoints](docs/milestones/bridge-prototype.md), including the separate unmerged two-leader pilot. Historical Blender sources, reference models, concepts and attribution remain recoverable at the [recorded checkpoint](docs/legacy-cleanup-review.md), following their approved removal from the current tree. No old model is packaged in the duel.

The camera and enemy-focus follow-up is in [PR #239](https://github.com/RonildoBraga/lauder/pull/239), tracked by [issue #238](https://github.com/RonildoBraga/lauder/issues/238) and stacked on PR #237. It adds a diagonal camera and a focus toggle for retreating while facing the opponent. The maintainer selected a **35° downward pitch** after the three-angle comparison. The full check and eight recorded Simulator runs pass on earlier source 83b79e7; decision record 16a202e retains that selection and review triage. The [prototype plan](docs/prototype-plan.md#camera-and-enemy-focus-follow-up--in-progress) preserves those results separately from current work.

[PR #242](https://github.com/RonildoBraga/lauder/pull/242), tracked by [issue #241](https://github.com/RonildoBraga/lauder/issues/241), adds orthographic projection, a bounded lateral enemy approach, committed ground warnings and movement-directed free slashes. The full check and six recorded Simulator runs pass on source 0e57b6d. Orthographic at 35° is the working preview after inspecting the matched-scale comparison; human phone acceptance remains open. The [current plan](docs/prototype-plan.md#duel-readability-follow-up--in-progress) records the verified delivery and remaining feedback gates.

The earlier flat-duel build **0.1.0 (48)** remains a historical comparison from source `aa1cb30`; its [delivery evidence](docs/prototype-plan.md#internal-testflight-build-48--available) is preserved separately from the new dungeon. Build47 preserves the earlier duel and build46 the bridge comparison.

## Play and contribute

Use Xcode 27.2 and an iOS 27 or later iPhone Simulator. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup and validation.

    ./apple/scripts/play
    ./scripts/check
    ./apple/scripts/playtest outdoor-journey outdoor-defence outdoor-recovery outdoor-focus outdoor-sprint outdoor-lunge outdoor-shortcut

For the projection comparison, use `./apple/scripts/play --camera-projection orthographic` or `--camera-projection perspective`. Debug scripts also retain `--camera-pitch 30.5`, `35` or `40`. The working preview uses orthographic projection at 35°, including its Release configuration. [Contributing](CONTRIBUTING.md#scripted-simulator-playtests) describes matched-scale recordings.

| Action | Keyboard | PS5 / Xbox | Touch |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Movement stick |
| Attack | F | R1 / RB | Attack |
| Sprint | Hold Shift | Toggle L3 / Left stick click | Run / Walk toggle |
| Guard | Hold Q | Hold L1 / LB | Hold Guard |
| Dodge | Space | Circle / B | Dodge |
| Focus / unfocus enemy | Tab | R3 / Right stick click | Focus / Unfocus |
| Pause / resume | Escape | Options / Menu | Pause / Resume |
| Menu confirm / outcome Retry | E | Cross / A | Dedicated button |

Sprint adds faster travel with stamina cost; its movement facing temporarily takes priority while retaining Focus. Focus otherwise lets the hero strafe or retreat while turning towards the enemy; a ground ring marks the selection. Without focus, Guard holds facing, while a free slash takes the movement direction when requested and commits when accepted. Release Guard to recover stamina. The enemy briefly seeks a side approach and commits its attack direction before preparation; amber ground shapes supplement the broad sweep and narrow thrust poses. Wait for recovery to punish. Dodge has a vulnerable start and finish. A room kill releases Focus and continues exploration. Death Retry restores the run at the checkpoint while keeping an opened shortcut; Pause Restart resets everything.

Simulator keyboard/pointer iteration is the everyday path. Live controller forwarding has not worked in the tested Simulator setup; controller enumeration is not proof of input delivery. Touch/controller comfort, audio, sustained phone performance and enjoyment need physical playtests.

## Project structure

    apple/
      sources/
        app/          App entry and stable world lifetime
        gameplay/     Session and authoritative value-only duel rules
        interface/    Shared input, touch capture and SwiftUI HUD
        world/        Collision, camera, primitive presentation and DEBUG scenarios
        content/      Checked mannequin poses and three generated combat sounds
          sprites/    Canonical generated pilot atlas pages and manifest
      tests/          Combat, input, lifecycle, projection and collision regressions
      scripts/        Simulator, verification and TestFlight tools
    blender/
      animations/     Basic body armature, mannequin poses and reproducible export
      scripts/        Active source-privacy helper and its tests
    sprites/          Sprite capture recipe, sampler, headless baker and offline validation
    docs/             Current contracts, research and historical records
    scripts/check     Shared full verification command

Keep one app/module and one hosted Swift Testing target. [Architecture](docs/architecture.md) describes the boundaries: input intents → fixed combat rules → resolved presentation. No custom ECS, extra engine or generic combat framework is introduced.

## Design and history

- [Sprite asset pipeline](docs/sprite-asset-pipeline.md) and [capture tools](sprites/README.md): current rendering, generated atlas ownership and bounded experiment gates.
- [Legacy cleanup record](docs/legacy-cleanup-review.md): approved removals, retained animation inputs and historical asset recovery.
- [Prototype plan](docs/prototype-plan.md): active scope, checks and next gates.
- [Gameplay walkthrough](docs/gameplay-script.md): the dungeon route from the player's perspective.
- [Touch controls](docs/touch-controls.md): capture, source selection and interruption rules.
- [Eitr study and roadmap](docs/research/eitr-gameplay-and-reset-proposal.md): dated evidence, limitations and later proposals.
- [Bridge checkpoints](docs/milestones/bridge-prototype.md) and [verification history](docs/bridge-prototype-plan.md): preserved project and release evidence.
- [Story bible](docs/story/story-bible.md) and [visual direction](docs/visual-direction.md): preserved creative references, not assignments for new production.
- [AGENTS.md](AGENTS.md): shared agent/reviewer workflow.

## Licence

MIT for the project. Preserve the separate provenance and licences of contributed assets, including when recovering historical files; see [art](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/README.md) and [Blender](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/assets/README.md).
