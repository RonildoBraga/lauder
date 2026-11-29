# Internal TestFlight 0.1.0 (55) — sprite preview

**Status: available to the existing Lauder internal testers.** Open **TestFlight → Lauder → Update** for **0.1.0 (55)**. Successful Apple processing, exact testing notes and unchanged tester access are verified. This is an unmerged review-branch preview, not adoption of the renderer into main or physical gameplay acceptance.

## Assignment and frozen source

On 30 November 2026 the maintainer instructed **“lets keep the sprite approach and deploy to my phone”** (project chat; no public permalink), after the original sprite-depth limitation was disclosed. This assigns a bounded Release/TestFlight preview; it does not convert prior failed visual gates into passes, assign new artwork/depth shaders, or establish phone acceptance.

[PR #301](https://github.com/RonildoBraga/lauder/pull/301) freezes **2fb6d1afe691021b09d3f343a647089f447d8fc4**, version **0.1.0 (55)**. Read-only Apple discovery identified Lauder's own app and checked accepted/processing reservations before selecting the unused build number. Main remains at **caefac980abe3c8c18c3fb724430344a2491736e** with the earlier 3D renderer; build 54 remains its available comparison. No runtime merge is assigned. [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281) track renderer and phone gates.

This documentation branch records the release without incorporating PR #301's application or tooling changes. Implementation references below point to that frozen source rather than implying those files are on main.

## What the preview changes

Only the hero and its baked sword/shield use directional colour/alpha sprites. Enemies, their weapons, the house, stairs, warnings and Focus ring remain 3D. Shared input, collision, damage, stamina, action phases and displacement keep their existing authority.

The existing atlas covers idle, run and slash. Unbaked locomotion uses labelled run approximations; Guard, Dodge, reactions, death and other unbaked states use diagnostic idle pictures. Dodge does not select slash. The HUD identifies **Sprite preview · enemies and world are 3D** and labels **Preview pose: …**. Startup verifies/loads the checked assets before play; failure blocks input/simulation with guidance rather than a silent fallback. Debug keeps the 3D control and calibration, while fixture/fault/trace paths are excluded from Release. See the frozen [presenter](https://github.com/RonildoBraga/lauder/blob/2fb6d1afe691021b09d3f343a647089f447d8fc4/apple/sources/world/SpritePilot.swift), [selection](https://github.com/RonildoBraga/lauder/blob/2fb6d1afe691021b09d3f343a647089f447d8fc4/apple/sources/content/SpriteAtlas.swift) and [startup](https://github.com/RonildoBraga/lauder/blob/2fb6d1afe691021b09d3f343a647089f447d8fc4/apple/sources/world/GameWorld.swift).

Two cached colour/white-silhouette render entities share two loaded pages, with one enabled at a time. Normal playback changes bindings without decoding/uploading images per frame. The hidden 3D reference still samples and fits grips; its unchanged grip gate is explicitly reference-only, not visible sprite-contact or CPU-saving evidence.

## Source checks and ordinary Simulator evidence

The initial full standard check passes in **145.036 seconds total** on runtime source **b8a6ad2bd2cc3abc8b57218b533440614095ebe6**. README editing during that run means its wrapper is not a clean-source-freeze receipt; it is not presented as one. The later **2fb6d1a** commit changes seven documentation files only. The authoritative archive workflow separately reruns and passes the complete check on clean frozen **2fb6d1a**, binding the successful check/log digest to the source tree and named preview branch before signing. No standalone native duration is inferred from its quiet archive log.

All ten ordinary **Debug** sprite routes complete on frozen **2fb6d1a**, with wrapper exit 0 in **342.923 seconds** and matching before/after source receipts:

| Route | Recorded frames | Outcome / coverage |
| --- | ---: | --- |
| outdoor-journey | 5,072 | Both rooms, cellar supplies, shortcut and mission exit |
| outdoor-defence | 567 | Directional block and timed evasion |
| outdoor-recovery | 138 | Pause/input release, fresh movement and Restart |
| outdoor-focus | 1,499 | Backpedal/strafe, fight and Focus release |
| outdoor-sprint | 400 | Faster travel, stamina exhaustion and recovery |
| outdoor-lunge | 592 | Sidestep and manual recovery counter |
| outdoor-shortcut | 4,512 | Upstairs control, death/Retry and optional return route |
| outdoor-retreat | 656 | Persistent pursuit through the door and around exterior walls |
| outdoor-pursuit | 1,285 | Live-guard upstairs/downstairs traversal |
| outdoor-pressure | 1,412 | Two guards descend/attack, actual defeat and Retry |

The [independent recorded-evidence review](https://github.com/RonildoBraga/lauder/pull/301#issuecomment-7261095635) audits all **16,133** CSV/sprite-frame pairs, **8,838** opponent rows and **231** source files. Actual bound frame/page/hash records match the canonical atlas; each records one enabled card, two cached cards, two textures and calibration disabled. All eight headings and all three baked clips occur. Six Dodge records select diagnostic idle with explicit reasons, and 45 records use the white hit-flash silhouette.

Two separate paused intervals, 46 and 19 rows, preserve position, health, stamina, pose time, source pose time and binding. Pressure records both guards attacking in the cellar; pressure/shortcut record zero health and subsequent Retry. The reviewer inspects **16 actual JPGs**, including ground, Guard/warnings, Focus, cellar, upstairs, two guards and reset. The mixed-rendering banner and Guard's orange diagnostic hint are observed. JPG marks are asynchronous: death-labelled stills already show Retry, so they are not proof that the reviewer viewed the death panel or an exact requested pose.

[Exact-source Check299](https://github.com/RonildoBraga/lauder/actions/runs/46298230422) succeeds. Independent source and evidence reviews have no outstanding finding within their declared preview scopes; the hosted Codex review completes with zero findings. Claude's requested review is not represented as approval merely because a request exists.

## Release, archive and integrity

The coordinator inspects actual no-argument **Release Simulator startup**, observing the hero sprite and mixed-rendering banner from the preserved, byte-bound app. Earlier Debug files left by Simulator's in-place bundle overlay are removed from the installed app bundle only; application Documents remain intact and the cleanup is recorded privately.

Interactive Release Guard/combat verification does **not** complete: desktop coordinate automation cannot obtain a usable window. The shared Debug Guard image is reviewed separately. Release startup, source exclusion checks and a passing Debug route cannot be presented as physical controls or fully exercised Release gameplay.

The source-bound archive workflow reruns the full check on clean **2fb6d1a**, creates the signed Release archive and verifies bundle/version/build, signing, matching symbols and resource integrity. An additional experimental-preview release-integrity preaudit passes **329 assertions**. These integrity assertions do not approve visual depth, animation coverage, phone performance or production adoption. Private archives, symbols, receipts and raw captures stay outside Git.

## Apple processing, notes and unchanged tester access

The API-authenticated upload completes, and the successful wait returns exit 0. Fresh Apple readback at **06:18:52.770278 AEDT on 30 November 2026** verifies:

| Gate | Actual readback |
| --- | --- |
| Lauder/build identity | Confirmed for version 0.1.0, build 55 |
| Upload processing | COMPLETE, zero upload errors |
| Build processing/expiry | VALID, unexpired |
| Audience/beta state | INTERNAL_ONLY, IN_BETA_TESTING |
| Existing intended testers | Build available; existing groups contain the build |
| Membership | Internal group set and testers unchanged |

The prepared **en-AU** testing notes are written and read back successfully. The exact text, locale, version/build and actual build relationship are verified, not merely the write-command exit status.

The final experimental-preview release-integrity audit passes **502 assertions**. The archive and source fingerprints remain unchanged after upload. This integrity scope does not certify full animation/depth acceptance, interactive Release Guard/combat, physical controls, sustained performance or production adoption.

No additional tester invitation, group/tester membership change, app uninstall, pricing/availability change or public App Store submission occurs. Simulator application Documents are unchanged across its generated-code cleanup; physical-phone data have not been inspected. Availability is established by processed-build and actual group/build/tester readback, not upload-command success alone.

## Remaining limitations and acceptance

The [original P2 report](p2-sprite-presenter.md) preserves the failed flat-card floor/weapon-depth gate and unaccepted colour match. This preview uses the same zero-bias upright representation, not a large offset or shader workaround. Unsupported poses are diagnostic approximations; they are not complete combat animation coverage. Eight-direction pictures can differ from continuous simulation facing/weapon contact. Unlit sprites receive no dynamic character lighting/shadows.

Loaded texture facts remain separate from allocation/residency: the two pages total **27,019,264 logical RGBA8 bytes**, but actual GPU allocation/residency, sustained phone frame pacing, thermal behaviour and visual comfort are unmeasured. Simulator frame times are not phone-performance proof.

Physical installation, touch/controller behaviour, readable action feedback and enjoyment await actual human testing. Verified TestFlight availability establishes delivery access only. Keep these unresolved acceptance gates explicit in #280/#281 and preserve the 3D comparison.
