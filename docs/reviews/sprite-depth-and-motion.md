# Sprite depth and motion — bounded implementation evidence

**Updated:** 30 November 2026. **Tracking:** [#303](https://github.com/RonildoBraga/lauder/issues/303), [PR #305](https://github.com/RonildoBraga/lauder/pull/305). **Status:** implementation and source-bound local verification complete; Claude’s actual implementation review and Check307 pass on reviewed `f164192`, whose tree is merged into main as `be89f42`. This report preserves the original capture/route sources below. [Build 56 delivery](sprite-depth-testflight-56.md) separately verifies archive-bound checking/signing, the single upload, completed Apple processing, exact notes and unchanged existing-tester access. It is available, with independent pre/post integrity audits passing 127/145 assertions; physical acceptance remains unmeasured.

## Change and source

The maintainer assigned correction of floor clipping and actual walk, Guard and Dodge sprites after reporting build 55 worked. [ADR 0026](../decisions/0026-capture-matched-sprite-depth.md) records the bounded design and [Claude's folded-card/colour alternative](https://github.com/RonildoBraga/lauder/issues/304). The hero/equipment now uses captured 21-box geometry with projected colour/alpha UVs instead of one upright plane. Enemies and world remain 3D. Collision, navigation, stairs, input, contact and the rule clock are unchanged.

The full check and paused comparison below bind to clean source **af2be21afdb8e7bb167b29d930f73dc2c799b43c**, tree **7b435db26a720b63f0ff807346c4a0eda4c945cf**. The later **2721620254e1a735c4708f977ca50ececf72ea27** change moves the unchanged Debug orientation expression inside `#if DEBUG` and directly uses fighter yaw in Release, removing an unreachable false-branch warning. It changes no capture pixels or Debug behaviour. A generic iOS Simulator Release build passes on `2721620`; that source warning is gone, with only pre-existing toolchain/SDK diagnostics. Ordinary routes and the separate actual Release startup below use that source.

## Capture and payload

The third fresh bake publishes schema 2 with **416 frames** over eight headings: idle 1, run 12, slash 13, walk 12, held Guard 1 and Dodge 13 samples per heading. Slash/Dodge share authored boundary samples between accepted phases; locomotion stays displacement-owned. Guard matches the braced Stage pose, fixed shield centre and fitted sockets. Moving Guard is still diagnostic rather than a composed gait animation.

Fixed rendering canvases and world scale remain unchanged. Packing removes transparent margins only, preserving the source crop, derived ground pivot and projected landmarks. Every retained opaque RGBA pixel matches its original rendered source. One transparent border pixel per packed frame, source padding 4, colour bleed 2 and no mipmaps remain explicit. Saved authoring/source hashes are unchanged; the open artist scene is untouched.

| Page | Dimensions | Logical RGBA8 bytes |
| --- | --- | ---: |
| 0 | 2048 × 2020 | 16,547,840 |
| 1 | 2048 × 1984 | 16,252,928 |
| 2 | 1240 × 120 | 595,200 |
| Total | Three pages | **33,395,968 / 31.85 MiB** |

The unchanged runtime cap is 33,554,432 bytes / 32 MiB, with maximum page dimension 2048 and runtime tier 128. The earlier oversized attempt was not published; the second attempt stopped at an optional-metadata validator error. The successful third capture is a real new bake, not an edited historical fingerprint. Logical page bytes are not measured GPU residency or CPU decoded-copy allocation.

Canonical manifest SHA-256: `b71be86e8fd5bb25d3130cd003f0a41f9f6d0a94310225d36d73f6889ba60c28`. [The committed manifest and pages](../../sprites/atlas) are the runtime payload; [capture/validation commands](../../sprites/README.md) describe regeneration.

## Checks and actual paused raster/depth comparison

The complete `./scripts/check` passes on clean `af2be21`, including formatting, build, hosted Swift Testing and resource/contracts. Native verification takes **152.629 seconds**. Portable suites include **35 payload/packing/mutation tests**, **26 raster-verifier tests** and **12 recording tests**.

The actual Simulator probe completes **750 lossless captures across 150 paused fixtures** on that same clean source. It reads back the selected/bound frame, material/texture and actual mesh buffers. Normal depth meshes have 504 vertices / 252 triangles; the flat negative has four vertices / two triangles. The fixed tolerance remains **2 pixels**.

- **144 ordinary positives:** six clips × eight headings × three flat storeys (ground/upstairs/cellar), using one selected pose per combination. Both isolated alpha registration and 3D floor/context depth have zero pixels outside tolerance. This is selected-pose evidence, not every-frame/every-phase coverage.
- **Two cover positives:** a front cover removes **1,464** pixels beyond tolerance while leaving **3,994**; identical cover behind removes **zero** beyond tolerance. Both match their 3D reference within the fixed tolerance.
- **Four intentional negatives:** missing, flipped and stale-frame controls fail registration/depth as intended. The original flat geometry passes isolated alpha registration but fails the depth comparison with **112** pixels outside tolerance. This demonstrates that correct picture placement alone cannot pass the depth gate.
- **Colour return:** 32/32 sampled pixels return from the white diagnostic pass. This proves restoration, not a match between Blender shading and the 3D control.

All 146 positive fixtures and four intended failures produce their expected result; the overall probe passes. Compact result SHA-256: `6d1071619ec155400bf38ba07ae5971b46f944588530aeb54ec6725caed89b35`. Full lossless screenshots, raw readbacks, source receipts and command logs remain in ignored verification storage. The [probe script preserved at the later native checkpoint](https://github.com/RonildoBraga/lauder/blob/fe92800895f0b20a91addb6d6afd0f616c75c44b/apple/scripts/sprite-probe) operates on a coordinator-built Debug app and an already booted Simulator; it does not build, uninstall user data, test a phone or measure performance.

## Ordinary gameplay and actual Release startup

All ten actual ordinary `--sprite-pilot` recordings pass on application/test/tooling source `2721620`: journey, defence, recovery, focus, sprint, lunge, shortcut, retreat, pursuit and pressure. Their summaries contain no failures, **4,385 recorded frames** and **320.118 seconds** in total. The exact selected/bound frame audit passes throughout. These routes cover cellar/upstairs traversal, live pursuit and multiple guards, accepted combat, exploration/shortcut state, Pause/release/restart and death Retry. Simulator timings are not phone performance.

The defence route ends at health 100 with a block and an evasion. Its render trace includes walk for 18 frames / nine different pictures, Guard for 28 frames / two headings, and Dodge for seven frames / seven different pictures, all without unsupported-state labels for those states. That recording displays Dodge active/recovery, not a windup frame: the accepted 30 ms windup can fit between rendered frames. Native phase/sample parity and the 13-pose bake cover the authored windup; it is not visually observed in this route.

Actual **no-argument Release startup** passes on `2721620`, separately from the Debug routes. Installed code hashes match the built Release app; all three bundled PNGs and the manifest match canonical payloads. Debug probe/playtest entry-point strings are absent. The inspected startup screenshot shows the coloured sprite with complete feet, ordinary HUD/doors/scenery and no load error or fallback. The Simulator app is updated without uninstalling user data. This local verification build still reports version/build 0.1.0 (55); it is **not** the delivered TestFlight archive from `2fb6d1a` and has not been uploaded.

## Remaining gates and limits

Paused fixtures alone do not prove controls, collision/contact timing, animation progression, Pause/recovery or Retry; the ordinary routes provide separate regression evidence above. Stair travel is exercised there, while the depth fixtures use flat storeys rather than arbitrary ramps. No terrain-aware feet, slope-conforming animation or universal sloped-floor clipping fix is claimed.

[Claude’s actual implementation review](https://github.com/RonildoBraga/lauder/pull/305#issuecomment-7262379531) accepts captured depth and finds no code blocker. Check307 passes on reviewed `f164192`; #305 is merged as `be89f42` with an identical tree. [The build-56 record](sprite-depth-testflight-56.md) owns the separately authorised delivery gates: archive verification, the single upload, Apple processing, exact notes and unchanged tester access pass. Independent pre/post integrity audits pass 127/145 assertions, with unchanged signed binary, symbols, resources and archive fingerprint. This status update changes none of the historical measurements or limitations above.

The 21-box depth method is specific to the current mannequin/equipment. It does not establish a general solution for skinned characters, cloth or arbitrary meshes. Moving Guard, backward/strafe, reactions, other attacks and death remain labelled unsupported approximations. Colour matching, dynamic character lighting/shadows, loaded residency, sustained phone performance, physical controls and visual acceptance remain unverified by this experiment.
