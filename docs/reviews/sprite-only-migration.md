# Sprite-only migration review

**Codex — implementer.** This report covers the implementation branch for [#355](https://github.com/RonildoBraga/lauder/issues/355), based on native checkpoint `fe92800895f0b20a91addb6d6afd0f616c75c44b`. [ADR 0038](../decisions/0038-sprite-only-presentation.md) records the authorised direction. The later [build-61 delivery report](sprite-stabilization-testflight.md) records the new upload; migration checks alone do not establish phone acceptance.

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

Fixed-view inspection also found that the nominally unlit exterior cap retained candle/stair reflections from a Principled surface. Unlit captures now use a pure Emission surface. An actual cap capture has identical RGBA pixels with all eight lights on or off, and a uniform interior excluding its antialiased edge. At that intermediate correction, genuine recapture changed only the 24 unlit RGB payloads; all 107 lit RGBA payloads and all 131 geometry/crop/pivot/alpha records remained unchanged. Nine unlit rectangles shared exact pixels; no sampling coverage or allocation changed. The actor field's producer inputs and output remained unchanged. The later section-colour correction is recorded below.

Automated review then identified a PNG/grid coordinate mismatch in the actor field. Its probe maps low runtime Z to UV V=0, while PNG decoding starts at high V. The conversion now reverses PNG rows into increasing runtime Z, preserving the world/UV convention and validity-mask order. Portable asymmetric 2×3 tests and actual production-probe lights at opposite 3×3 corners verify both axes: logical peaks are cells 0/8, versus raw PNG peaks 6/2. A genuine field-only rebake exactly reverses each floor's colour rows; masks, coordinates, outside colour and minimum remain unchanged. House/actor capture inputs and pixels remain unchanged. The final field is still 68,194 bytes and 2,160 cells.

The other automated finding was an eight-page production cap incorrectly applied to the existing offline 256-tier export. Production/house retain the default cap; the comparison can use additional pages. A 16-page fixture verifies comparison acceptance and production rejection. At that intermediate policy refresh, genuine hero/sentry/house captures preserved all production PNG hashes and frame/pose/depth/crop/coverage metadata; generated changes were confined to source receipts. The actual sentry 256 CLI completes unpublished with 736 frames, 23 pages and 236,336,064 logical RGBA bytes. Runtime validation rejects that high tier. Its allocation is private comparison data, outside the unchanged production budgets.

An independent code audit found that clearing a structural wall's sprite identity could retain a native model. Swift and Python now require every structural non-site box to have sprite identity and exactly one cutaway owner; the reviewer reran the mutation and verified rejection. Intentional simple terrain/cue geometry remains exempt. No other actionable runtime/lifecycle/clock/tint/tooling finding was reported by that audit.

## Remaining evidence

Dynamic actor shadows are not implemented. The isolated occlusion receiver failed the no-caster floor control. Initial grounding controls had no positive result; the later near-contact follow-up below narrows that observation. A supported actor-shadow method and sustained sprite GPU/memory/thermal measurements remain separate gates.

Simulator routes cannot establish physical controller/touch delivery or human enjoyment. The later authorized [sprite TestFlight build 61](sprite-stabilization-testflight.md) has verified Apple processing and existing tester access. The earlier native build 60 and cancelled build-61 attempt remain historical. Claude's final migration re-review is received; the stabilization has independent/automated reviews, while its separate Claude request remains unanswered. Exact-tree CI and merge are recorded on their respective PRs; delivery does not establish physical acceptance. [#343](https://github.com/RonildoBraga/lauder/issues/343) and [#330](https://github.com/RonildoBraga/lauder/issues/330) remain independent work.

## Claude review fixes, 3 December

[Claude's independent implementation review](https://github.com/RonildoBraga/lauder/pull/356#issuecomment-7360385705) found no runtime defect and raised bake, receipt, tooling and documentation findings. The maintainer chose **“Restore readable dark-stone colours”** (project chat, 3 December 2026). The resulting capture derives 17 wall-base upper faces and eight doorway jambs from exported ownership, without individual house-ID exceptions. Only their camera rays receive authored section colour; non-camera surfaces still block physical light. Lit surfaces retain AgX, the existing look, exposure 0.63 and denoising. Unlit caps and gameplay cues use pure Emission, Standard, zero exposure and no denoising so declared colours survive capture.

The actual five-frame Blender pilot verifies a formerly black wall top at mean RGB (103.49, 94.91, 80.38), a jamb at (57.63, 65.40, 68.74), an unchanged lit floor, unchanged geometry/alpha/canvas/pivots, and cap light-invariance. The cue is (242, 179, 84), within one unit of declared (242, 178, 84). Other sampled side-face RGB differs by a mean 0.25/255; it is not claimed byte-identical.

Genuine full capture `083084c` publishes all 131 owners. **49 RGB frames change**: 17 section faces, eight jambs and 24 unlit parts; **82 RGBA frames stay identical**. All 131 alpha payloads, crops, canvases, pivots and the geometry/visibility snapshot are unchanged. House pages and total logical allocation remain as tabulated above. Actor atlases, actor field and world payloads are unchanged. The earlier 107-lit/24-unlit equality statement describes the preceding Emission-only correction, not this later section-colour change.

The field receipt now records and verifies the resolved Float32 exposure (0.6299999952316284), view transform, look, display and gamma. A genuine field-only rebake reproduces the corrected field byte-for-byte. Python validates the same grid/origin limits as Swift. Geometry export always builds current source and freezes its inputs; the capture consumes the verified executable/resource/source binding instead of stamping current hashes onto a supplied old app. The plan-only packing number is explicitly an estimate, not an upper bound. Orphaned card-probe scripts and their sampler were removed; active depth, image, resource and recording checks remain.

The static stairs view now uses a legal ground landing. Six focused house tests pass, including actual fixture traversal and tint checks. Contribution/licensing/LFS/release policies are restored, actor command paths corrected, retired commands marked historical, orphan reports indexed, and contradictory ADR claims retired. The merged main status is reconciled while preserving build 60, cancelled build 61, and the independent #343/#346 evidence.

Full `./scripts/check` on `083084c` passes **383 Debug and five optimized Release tests**, with no failures or skips, in 323.75 seconds; all 204 checked inputs remain unchanged. The additional headless Blender owner/duplicate-floor, capture/cap and opposite-corner probe regressions also pass with frozen inputs. They run manually: normal CI has no Blender and cannot detect those rendering defects by portable metadata tests alone. The section-appearance pilot is another actual manual capture, separate from those guards. Final-head CI and Claude's re-review remain recorded on the PR rather than inferred from these local checks.

## Near-contact shadow follow-up

On 3 December 2026, a separate Swift 6 virtual RealityView fixture tested a closed lit box 2 cm above a closed checker slab. Fourteen cases, two captures each, compare grounding off/on with orthographic and perspective cameras, default/controlled environment lighting, and lit/unlit receivers. Ordinary non-proxy directional-light shadows supply a separate positive control. This is synthetic fixture evidence, not production actor, floor-stack or phone acceptance.

Grounding produces a genuine but very thin shadow on the lit floor in both camera types. An independent receiver-pixel audit finds 356 changed warm floor pixels in the orthographic pair; 163 remain when each pixel's full 3 × 3 neighborhood must also be floor. One pixel with a full 5 × 5 floor neighborhood changes from RGB (180, 133, 86) to (170, 124, 79). The perspective pair also darkens receiver pixels. Both ordinary directional-light controls darken their lit floors.

The same near-contact grounding pair with an **UnlitMaterial receiver has zero changed receiver pixels** in the conservative floor-interior mask. Its paired stability frames are also unchanged there. The ordinary directional-light/unlit-floor control likewise has no receiver change. These are measured material controls, not proof of platform-wide unavailability. The fixture changes several variables relative to the initial floating-box study, so it does not identify which one enabled the lit-floor contact result.

Analysis excludes the teal caster and blue-black background using actual baseline floor colours; transient system overlays outside the receiver do not count. An initial analytical projection mask incorrectly treated camera scale as the complete view height and excluded the contact region. That analysis is retired and retained privately; its zero-floor conclusion is not accepted. Conservative erosion removes most of the thin contact effect, so it must not be interpreted as absence when independent baseline floor pixels darken.

Simulator and separately signed iPhone fixtures use byte-identical Swift source, checker texture and Info.plist; source, binary, component readbacks, paired captures and analysis hashes are retained privately. The subsequent [phone validation](sprite-phone-validation.md) reproduces both lit-floor positive controls and the unlit-floor negative on the baseline iPhone. Normal optimized Release source `837eb1b` was also installed directly and profiled, preserving the backed-up data; it is not a new TestFlight upload. The measured route supports smooth frame pacing, while Fair throughout is not a Nominal cold baseline or an energy comparison. No decal or native fallback has been silently substituted.

A further bounded Simulator study implements Claude's exact three-render mask: receiver pixels are identical in floor-alone and caster-present, grounding-off renders, within the floor raster. No colour thresholds or erosion are used. The lit floor/lit closed caster positive darkens 330 receiver pixels (maximum 18 RGB); the black-base, specular-zero, roughness-one emissive PBR floor has zero changes, as does a lit floor with an UnlitMaterial closed caster. Stability pairs agree. The PBR base is numerically verified as RGBA (0, 0, 0, 1). Its floor-only pixels differ from a tone-map-enabled Unlit reference at only two pixels by at most one RGB unit; this does not establish equivalence to production's tone-map-disabled path. The alpha-card experiment was skipped after its prerequisite Unlit closed-caster positive failed. These results establish no production-compatible shadow method, phone cost or platform-wide failure.

## Post-merge stabilization

Claude's [final re-review](https://github.com/RonildoBraga/lauder/pull/356#issuecomment-7362368752) confirms all nine findings fixed at `994a377`, whose tree merged as `be6a55a`. [#357](https://github.com/RonildoBraga/lauder/issues/357) corrects section-colour wording and decision attribution and checks the exported layout's content hash before capture. The palette remains authored colour through the lit transform, not literal sRGB or human-accepted phone appearance. Twelve portable house tests include changing a real doorway while code/geometry receipts stay unchanged; capture is rejected before starting Blender.

The strict validator fingerprint is preserved. A genuine current-source geometry export and full 131-part recapture reproduce all 13 production PNGs, all frame/instance records, actor/field/world data and canonical Blender sources exactly. Only the house manifest's validator fingerprint changes. No image, geometry, animation, gameplay or allocation change is introduced. The completed [build-61 TestFlight delivery](sprite-stabilization-testflight.md) records the actual archived source and Apple availability. The [prototype plan](../prototype-plan.md) and #355 retain the remaining evidence.

## Bounded material follow-up

A later Simulator-only study tests a baked-texture base-colour PBR receiver with explicit no-IBL binding, zero specular/emission, roughness one and one downward shadowless directional light. The initial four predeclared intensities and a separately bounded five-setting follow-up share source/binary and preserve the original captures. All nine paired settings are stable. None meets the predeclared all-floor within-one-RGB tolerance against the production tone-map-disabled Unlit reference. The best mean absolute RGB error is **4.323679** at intensity **3500**, with maximum channel error **30**. This is a finite scalar-light search, not a mathematical impossibility claim.

On the separate lit checker receiver, a black-base emissive PBR closed caster produces **330** darkened receiver pixels, maximum channel delta **18**. A matched synthetic alpha/filled thin-slab contrast produces **55 versus 112** changed pixels over **518,830** common exact receiver pixels, with 60 differing effect vectors and 57 filled-only responses. Alpha opens 6,612 additional camera-visible floor pixels. The binary-alpha texture contains 2,446 transparent and 1,650 opaque texels; the filled control is fully opaque. Executables/geometry match within that contrast, and actual material readbacks show opaque blending with threshold 0.5. Receiver pixels are stable between paired captures; some pixels outside the floor vary.

This supports alpha affecting this synthetic closed slab's contact-shadow footprint, not accurate silhouettes on production capture-matched depth meshes. No material replacement, dynamic actor shadow, animation/stair/stacked-floor/cutaway acceptance, physical-device result or GPU/thermal cost is established. Production keeps its unlit sprites unchanged; #355 retains the shadow and sustained-performance work.
