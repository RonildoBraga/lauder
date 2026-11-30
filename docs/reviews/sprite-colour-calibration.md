# Shared hero and workshop colour correction

**Date:** 30 November 2026. **Agent:** Codex, implementer. **Tracking:** [#304](https://github.com/RonildoBraga/lauder/issues/304). **Intended preview:** 0.1.0 (58). **Record:** source-bound pre-upload evidence; current delivery receipts are on [PR #313](https://github.com/RonildoBraga/lauder/pull/313). The [current plan](../prototype-plan.md) and GitHub receipts own final review/delivery state.

## Assignment and unchanged scope

Claude relays the maintainer's choice **“Brighten to match”** in [the assignment](https://github.com/RonildoBraga/lauder/issues/304#issuecomment-7264739840): re-bake the hero and workshop with +0.63 stops and deliver a reviewed phone preview. Colour acceptance remains for the maintainer; a bake or successful upload does not close #304. Other rooms, palette, camera, sample counts, geometry, animation timing and the 32 MiB hero cap stay unchanged. The preview includes Claude's separately reviewed single-hero icon from [PR #314](https://github.com/RonildoBraga/lauder/pull/314), exact source `aa606b4`.

Only `sprites/mannequin.json`'s shared exposure changes, from 0 to 0.63. The workshop derives that render recipe one way. Both exports use the saved sources, run headlessly in separate scratch processes and leave the open Blender document and authored source files unchanged. The actual Blender exposure is recorded raw as binary32 `0.6299999952316284`; both validators compare the exact binary32 representation, not a tolerance or a rounded observation. Each has a one-ULP wrong-exposure rejection test. No other rendering gate is loosened.

## Re-bake evidence

| Property | Hero | Workshop |
| --- | --- | --- |
| Samples/geometry | 416 frames / six clips / eight headings, unchanged 21-box assembly | 26 boxes / 156 face charts, unchanged snapshot and UVs |
| Logical RGBA allocation | 33,482,368 bytes / three pages; 72,064 below 32 MiB | 3,769,920 bytes / 1020×924, unchanged |
| Measured linear-energy change | ×1.543110 / +0.62584 stops | ×1.548159 / +0.63055 stops |
| Newly clipped opaque RGB255 channels | 0 | 0 |
| Registration | Source canvases, source ground pivots and poses unchanged; world landmark registration preserved | Box geometry and all face rectangles unchanged |
| Alpha | Exposure-dependent antialiased changes, detailed below | Exactly unchanged |

The requested +0.63 stops predicts ×1.547565 in linear light. The energy statistic uses nonclipped channels whose old encoded values are 32–200; it is not a claim of universal live-world colour matching. Clipping checks cover every opaque captured frame/chart pixel before and after. Logical bytes are pixel allocation arithmetic, not measured GPU residency or sustained phone performance.

Two independent +0.63 captures produce byte-identical decoded RGBA for all 416 frames. A six-frame zero-exposure control reproduces the original canonical nontransparent RGBA and alpha exactly. This distinguishes the exposure-dependent alpha change from changed model geometry or observed random regeneration drift. Captured authored rig, pose-resource and linked-source hashes remain identical.

The hero's antialiased alpha differs in 363,837 aligned-canvas bytes, with a maximum difference of 14/255. Five crop bounds move one pixel; their crop-relative pivots and projected-landmark coordinates adjust by the same pixel, preserving the original world origin. Deterministic repacking changes 80 packed frame records and grows the third page from 1240×120 to 1420×120. There is no image rescaling, reduced sample set, fitted pivot, gameplay offset or added depth bias. The other pages remain 2048×2020 and 2048×1984. Actual runtime edge/registration inspection remains required; metadata alone is insufficient.

Portable validation passes, including 36 hero and 14 workshop tests. Initial failed exposure-validation output, both independent captures, the zero-exposure control, original payloads and full numerical comparisons remain private in ignored verification output. Failure evidence is preserved; no original build 57 source/archive/captures were overwritten.

## Simulator and review gates

The full standard check passes on application/resource source `c0ebec9` (156.084-second native phase). A fresh Release Simulator build passes separately. Twelve matching static live/baked views are captured with the same fixed camera and workshop geometry. A clean frozen-source raster/depth run passes all 750 captures / 150 fixtures on `c28dc0b`: 146 positives and four effective negatives, with the rule clock at zero and host source/input guards intact. An earlier complete capture was correctly rejected because a documentation commit changed its HEAD during capture; that failed run remains preserved and is not relabelled.

Afterward, `21a523c` adds only the exact three reviewed icon files relative to the passing raster source: generator, icon and CONTRIBUTING description. Defence, cross-floor pursuit and two-enemy pressure smokes pass on that combined source (65.431 seconds / 875 frames). Actual no-argument Release startup is inspected after it settles: hero/world visible, successful baked-workshop banner, build 58 resources matching canonical bytes and seven Debug-only keys absent. The first early screenshot showed SpringBoard and is not used as startup proof. Static colour checks, frozen raster fixtures, ordinary routes and Release startup remain distinct evidence.

Fixed regions were selected and corrected against the original baseline **before inspecting candidate output**, then frozen. Native ImageIO converts both images to sRGB; measurements use linear-sRGB luminance. Thirteen unchanged control comparisons, including the live hero head, are pixel-identical (maximum channel difference zero). All candidate page hashes match the actually bound images. No fitting, changed patch coordinates or live-world lighting adjustment is used.

| Fixed region, top-left x/y/width/height | Live minus original bake | Live minus corrected bake |
| --- | --- | --- |
| Floor left of rug: 1100/600/40/20 | +0.6103 stops | −0.0251 stops |
| Floor at stair foot: 1320/825/32/16 | +0.6269 | +0.0078 |
| Room-facing wall: 1230/340/40/24 | +0.9487 | +0.3125 |
| Second selected wall: 1590/690/40/20 | +1.0641 | +0.4278 |
| Original 32 head pixels | +0.6394 | 0.0000 median |

For the head, the live median RGB is `[90,193,201]`; the old sprite is `[73,158,165]` and the corrected sprite `[91,193,202]`. Positive gaps mean the live reference is brighter. The floors/head now match closely, while vertical walls retain a 0.31–0.43-stop lighting residual. More global exposure would overcorrect the hero/floors. No fill-light change is assigned by this correction; the maintainer can evaluate the residual in the phone preview.

The private measurement checker also reconstructs all 416 source-canvas pivots/landmarks before comparing them, and rejects deliberate one-pixel pivot/landmark errors. The first attempted checker incorrectly treated packed pivots as world geometry; that failed record and its original patch plan remain preserved. Correcting the oracle does not relax camera, source-world geometry or fixed-region checks. Newly clipped opaque channels/white pixels remain zero across all 416 source canvases and 156 house charts.

| Original baked workshop | Corrected baked workshop |
| --- | --- |
| ![Original exposure](house-texture-pilot/workshop-baked.png) | ![Plus 0.63 stops](sprite-colour-calibration/workshop-baked.png) |

![Corrected workshop at the ramp](sprite-colour-calibration/ramp-baked.png)

These are original, unedited Simulator captures. Source PNGs, full numerical results, failed controls and runtime source binding remain in ignored verification output. Static colour/registration results establish neither measured phone performance nor artistic acceptance. Independent source review finds no code blocker; the crop-relative metadata wording correction is incorporated above. Claude's actual [colour review](https://github.com/RonildoBraga/lauder/pull/313#issuecomment-7265195929) finds no blocker, independently confirms the gain/clipping/packing results and retains the wall residual and tight budget. Source review of the exact icon also finds no blocker. Final-head CI and signed delivery gates remain separate; current receipts are on #313.

## Phone preview contract

Finish independent review and exact-source CI, then freeze a clean named review branch with Lauder's discovered unused build number. The existing API-authenticated internal TestFlight workflow must rerun its archive-bound standard check and verify signed source/resources/symbols, process exactly one upload, wait for Apple COMPLETE/VALID and original tester access, write/read back exact notes, and pass an independent post-upload integrity audit. Preserve original branches, archives and tester membership. The maintainer's colour feedback stays separate from technical delivery. [Claude's closed build 57 physical check](https://github.com/RonildoBraga/lauder/issues/281#issuecomment-7264847539) remains attributed to that source: bucket-level frame summaries, pre-existing Serious thermal state and post-attach total Metal allocation do not establish build 58 performance or isolated sprite residency. Known pose/terrain/budget limits remain recorded; no additional clips or atlas move is included here.
