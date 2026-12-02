# Sprite-only migration review

**Codex — implementer.** This report covers the implementation branch for [#355](https://github.com/RonildoBraga/lauder/issues/355), based on native checkpoint `fe92800895f0b20a91addb6d6afd0f616c75c44b`. [ADR 0038](../decisions/0038-sprite-only-presentation.md) records the authorised direction. It is not evidence of a new TestFlight upload or phone acceptance.

## Changes

Debug and Release prepare the same hero, shared sentry and placed-house sprite resources. Rules, input, navigation, elevation, stairs, combat, fixed camera and section/cutaway ownership remain. Failed assets disable the stage and gameplay; there is no native fallback. Release advances the existing animation clock without updating the hidden reference skeleton, IK, props and materials each frame. Debug retains independent reference sampling for validation.

The native house lighting, indirect-map uploads, candle/room/workshop diagnostics, probe selectors and dependent checks/resources are removed. Actual world-geometry export, pixel/depth checks, recording lifecycle, resource/startup tests and release/data-preservation tools remain. Existing simple outdoor terrain/cues and their two shadowless lights remain; unlit sprites do not receive them.

Static house owners are freshly captured in their actual placements with the full physical house blocking light. Camera-hidden roofs/walls still occlude candles/sun during capture. Actors and movable doors/gates do not contribute stale transport. Neutral actor images receive approximate colour from a 2,160-cell, three-floor baked field, with wall-aware interpolation, stair blending, a readability minimum and temporal smoothing. The field contains AgX display-RGB white-probe multipliers, not physical irradiance.

## Production assets

| Family | Frames / placed owners | Pages | Allocated RGBA bytes |
| --- | ---: | ---: | ---: |
| Hero | 416 | 2 | 31,457,280 |
| Shared sentry | 736 | 7 | 59,562,176 |
| House | 131 | 4 | 25,675,520 |
| Total | | 13 | **116,694,976** |

This is 111.29 MiB against the existing 112 MiB ceiling. No animation heading, phase, sample or capture resolution was removed. Deterministic packing and exact RGBA deduplication share pixels while preserving separate frame/depth/instance metadata. The house meets its 32 MiB hard limit but still exceeds its aspirational 8 MiB target. These are allocated logical image bytes, excluding mesh buffers, decoded copies and actual process/GPU residency.

## Approved authored cleanup

The maintainer explicitly approved deleting `blender/lighting/room-comparison/room.blend` and removing only the canonical house's unused `Lighting/Candle pilot` collection, containing `lighting.pilot.room`, `lighting.candle.0` and `lighting.candle.1`. [Approval relay](https://github.com/RonildoBraga/lauder/issues/355#issuecomment-7343452270).

The cleaned source preserves all 180 visual objects' geometry, topology, transforms and parenting, all four floor-inspection View Layers, the aligned three floors and both stairs. The production lighting rig still reloads its relative canonical library without missing objects/libraries. The open artist document and unrelated work were untouched.

Removal-only controls use fresh exports and genuine post-cleanup field/house captures to reproduce the previous runtime geometry, field, image pages and frame/depth/instance metadata byte-for-byte. Only the legitimately changed source receipts differ. This proves the bounded authored cleanup, not the lighting correctness of those earlier captures. The actor capture inputs are unchanged.

| Artifact | SHA-256 after cleanup |
| --- | --- |
| Canonical `house.blend` | `62a1b58c7fea63f15fd8655dc9b841e0aa28297419d42aa4bf1bca96a374fd33` |
| World JSON | `fe38296e13f643ba60dea2830d3ac904191e3d14cff319d134a4d628626bea51` |
| Runtime geometry snapshot | `e936418a1a6a01275da1d63b54c111ff39ced497e204d35112cc313f818f5eaf` |
| Baked actor field, removal-only control | `c717377ff6f91c3a101dfb2ec0911c4fe468dc5afe5a0cd5887c27241056c0ed` |
| Final actor field, corrected row order | `9f8031e85281ffe5d3058ad8cd86c23a9b64cc6f83c654c8024bff7c94e60a9d` |

## Verification

The shared runtime at `54af864cb9b88bee7cba449f16cef286686cde91` passes the full `./scripts/check`: 382 actual Debug tests and five optimized Release startup/resource tests, no failures/skips, with unchanged checked inputs. All 13 rendered gameplay routes pass: 76 steps and 23,466 frames with actual sprite/depth/resource bindings. The subsequent producer corrections below preserve runtime code, actor atlas inputs and geometry; final asset-source checks, affected visual regressions and CI outcomes are tracked on [#356](https://github.com/RonildoBraga/lauder/pull/356).

Earlier visual inspection found a capture defect even though that candidate's metadata/rule tests and five rendered routes passed: the cellar floor was darker than the assembled Blender proof. Those earlier results are not final visual acceptance.

The baker looked up replacement surfaces by runtime sprite identity in a map keyed by structural node identity. For floor owners whose IDs differ, a camera-hidden coplanar source surface remained, falsely shadowing the replacement. The correction uses the source's explicit sprite identity, validates all 131 capture owners, checks source/replacement world-corner parity and rejects remaining coincident shadow casters. No gameplay geometry, exposure or lighting-authority change is required.

An actual three-render control reproduces the dark duplicate-owner failure, removes the duplicate and compares the corrected capture with the saved source. Across the common near-opaque pixels (alpha > 250), mean floor red is 4.629 before versus 46.994 corrected; corrected/reference mean RGB error is 0.000251 on a 0–255 scale. These images preserve the rendered RGBA pixels; metadata alone was stripped. The owner-corrected genuine 131-part recapture changes only the cellar slab and four upper slabs; geometry, crops, packing and allocation are unchanged. That field recapture is byte-identical. Exact-source final check and route results are tracked on [#355](https://github.com/RonildoBraga/lauder/issues/355) and its implementation PR.

| Duplicate physical owner | Correct replacement, same exposure |
| --- | --- |
| ![Incorrect duplicate floor shadow](sprite-only-migration/floor-before.png) | ![Corrected floor capture](sprite-only-migration/floor-corrected.png) |

Fixed-view inspection also found that the nominally unlit exterior cap retained candle/stair reflections from a Principled surface. Unlit captures now use a pure Emission surface. An actual cap capture has identical RGBA pixels with all eight lights on or off, and a uniform interior excluding its antialiased edge. Genuine recapture changes only the 24 unlit RGB payloads; all 107 lit RGBA payloads and all 131 geometry/crop/pivot/alpha records remain unchanged. Nine unlit rectangles now share exact pixels; no sampling coverage or allocation changes. The actor field's producer inputs and output remain unchanged.

Automated review then identified a PNG/grid coordinate mismatch in the actor field. Its probe maps low runtime Z to UV V=0, while PNG decoding starts at high V. The conversion now reverses PNG rows into increasing runtime Z, preserving the world/UV convention and validity-mask order. Portable asymmetric 2×3 tests and actual production-probe lights at opposite 3×3 corners verify both axes: logical peaks are cells 0/8, versus raw PNG peaks 6/2. A genuine field-only rebake exactly reverses each floor's colour rows; masks, coordinates, outside colour and minimum remain unchanged. House/actor capture inputs and pixels remain unchanged. The final field is still 68,194 bytes and 2,160 cells.

The other automated finding was an eight-page production cap incorrectly applied to the existing offline 256-tier export. Production/house retain the default cap; the comparison can use additional pages. A 16-page fixture verifies comparison acceptance and production rejection. Genuine hero/sentry/house refreshes preserve all production PNG hashes and frame/pose/depth/crop/coverage metadata; generated changes are confined to source receipts. The actual sentry 256 CLI completes unpublished with 736 frames, 23 pages and 236,336,064 logical RGBA bytes. Runtime validation rejects that high tier. Its allocation is private comparison data, outside the unchanged production budgets.

An independent code audit found that clearing a structural wall's sprite identity could retain a native model. Swift and Python now require every structural non-site box to have sprite identity and exactly one cutaway owner; the reviewer reran the mutation and verified rejection. Intentional simple terrain/cue geometry remains exempt. No other actionable runtime/lifecycle/clock/tint/tooling finding was reported by that audit.

## Remaining evidence

Dynamic actor shadows are not implemented. The isolated occlusion receiver failed the no-caster floor control. Initial grounding controls had no positive result; the later near-contact follow-up below narrows that observation. A supported actor-shadow method and sustained sprite GPU/memory/thermal measurements remain separate gates.

Simulator routes cannot establish physical controller/touch delivery or human enjoyment. Latest delivered TestFlight remains native build 60; build 61 was cancelled before archive/upload. Claude's implementation review, exact-head CI, merge and any new delivery retain their respective gates. [#343](https://github.com/RonildoBraga/lauder/issues/343) and [#330](https://github.com/RonildoBraga/lauder/issues/330) remain independent work.

## Near-contact shadow follow-up

On 3 December 2026, a separate Swift 6 virtual RealityView fixture tested a closed lit box 2 cm above a closed checker slab. Fourteen cases, two captures each, compare grounding off/on with orthographic and perspective cameras, default/controlled environment lighting, and lit/unlit receivers. Ordinary non-proxy directional-light shadows supply a separate positive control. This is synthetic fixture evidence, not production actor, floor-stack or phone acceptance.

Grounding produces a genuine but very thin shadow on the lit floor in both camera types. An independent receiver-pixel audit finds 356 changed warm floor pixels in the orthographic pair; 163 remain when each pixel's full 3 × 3 neighborhood must also be floor. One pixel with a full 5 × 5 floor neighborhood changes from RGB (180, 133, 86) to (170, 124, 79). The perspective pair also darkens receiver pixels. Both ordinary directional-light controls darken their lit floors.

The same near-contact grounding pair with an **UnlitMaterial receiver has zero changed receiver pixels** in the conservative floor-interior mask. Its paired stability frames are also unchanged there. The ordinary directional-light/unlit-floor control likewise has no receiver change. These are measured material controls, not proof of platform-wide unavailability. The fixture changes several variables relative to the initial floating-box study, so it does not identify which one enabled the lit-floor contact result.

Analysis excludes the teal caster and blue-black background using actual baseline floor colours; transient system overlays outside the receiver do not count. An initial analytical projection mask incorrectly treated camera scale as the complete view height and excluded the contact region. That analysis is retired and retained privately; its zero-floor conclusion is not accepted. Conservative erosion removes most of the thin contact effect, so it must not be interpreted as absence when independent baseline floor pixels darken.

Simulator and separately signed iPhone fixtures use byte-identical Swift source, checker texture and Info.plist; source, binary, component readbacks, paired captures and analysis hashes are retained privately. The subsequent [phone validation](sprite-phone-validation.md) reproduces both lit-floor positive controls and the unlit-floor negative on the baseline iPhone. Normal optimized Release source `837eb1b` was also installed directly and profiled, preserving the backed-up data; it is not a new TestFlight upload. The measured route supports smooth frame pacing, while Fair throughout is not a Nominal cold baseline or an energy comparison. No decal or native fallback has been silently substituted.
