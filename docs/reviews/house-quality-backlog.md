# House quality backlog

Tracking: [readability #345](https://github.com/RonildoBraga/lauder/issues/345), [lighting cost #346](https://github.com/RonildoBraga/lauder/issues/346), [source validation #347](https://github.com/RonildoBraga/lauder/issues/347) and [Release integration #348](https://github.com/RonildoBraga/lauder/issues/348). [ADR 0037](../decisions/0037-native-house-rendering.md) records the maintainer’s choice of native sunset/candle rendering for normal releases. Main’s sound library, provenance checks and documentation are preserved.

## Changes

- A shadowless 300-lux light affects only indoor actor layers, keeping poses readable outside the candle cones without brightening room surfaces. Focus and sealed caps use unlit cue materials. The cap’s sprite metadata explicitly matches that material.
- The exterior fill SUN loses its redundant opposite shadow. Candle components update only when a lamp’s enabled state changes. Actor dictionaries, snapshots, counterfactual controls and validation telemetry compile only in Debug.
- Room-facing gate/opening faces use the ground-floor lighting zone rather than sunset. The geometric rule is restricted to existing exterior ground-door portals and wall thickness, with outward, solid-wall and cross-floor negatives.
- The source receipt locks 89 references instead of 44, including exterior portals, gate, opening/frame owners and doorsteps. Generated floor-Collection edits fail before mutation. Portable level validation rejects the demonstrated out-of-site, missing-interior and unbounded-height cases.
- Normal Release directly prepares the native house. The temporary preview flag is removed; sprite/room/candle/workshop resources remain available in Debug and are excluded from Release. Standard checks now also build optimized Release and execute startup and recursive Bundle-inclusion/exclusion tests. The release workflow uses that same gate.

## Source and image proof

The saved house is `43119856cb4a4baed9cffc0c17ff8b746de4f588760637190bc3e8c921fefcd0`. Its migration preserves all 414 objects and byte-identical world/candle JSON. World hash remains `9499f3fc584441d4c52bcaf25d1fd3a085674ed1b32bc125ff41873baf7ffc8a`: gameplay, stairs, collision, mission pickups and authored geometry do not change.

Thirteen portable tests, 22 shell controls plus cold-session UI and 55 source/exporter controls pass; the new reference/data regressions fail before the fix. Actual house, neutral-16 and both 512-sample indirect captures refresh the strict dependencies. Stable hero/sentry inputs and the unchanged workshop snapshot retain their original genuine captures.

All six asset validators pass. Of 58 house archetypes, only the cap’s appearance changes; geometry, crop, instance ownership and the 0.5-opacity mask remain unchanged. Eleven of twelve PNG/HDR payloads are identical. Exactly 28 gate/opening triangles change from outside to ground lighting; other triangles, blockers, lights and the indirect HDR payload remain identical. Logical allocation remains **117,414,144 / 117,440,512 bytes**, not measured GPU residency.

## Supported native GPU controls

Ten native-Mac GPU cases use production HouseLighting, WorldModels and Mannequin code, with a UIKit-to-AppKit colour adapter and the unchanged fixed-camera offset. Both hero and guard are tested at the doorway, inside, on stair 0, in the cellar and outside. Every indoor case makes all 10,549 masked actor pixels readable; static-floor pixels remain identical across the fill toggle. Outdoor actor pixels are also identical across that toggle. The lower 60-lux trial failed limb readability; 300 lux is the verified setting.

These original images show an isolated static doorway actor control, not full-house gameplay or an iPhone capture:

| Actor fill off | Actor fill on |
| --- | --- |
| ![Black doorway actor](house-quality/door-before.png) | ![Readable doorway actor](house-quality/door-after.png) |

The M3 Max reports Apple6 support. Apple documents that [Apple6-capable devices lift the legacy dynamic-light limit](https://developer.apple.com/documentation/realitykit/spotlight); the tested Simulator does not provide equivalent light-layer filtering. Component and traversal tests in Simulator do not establish supported-device illumination or sustained performance.

## Integration and remaining gates

The optimized iOS Simulator app builds for testing and contains native house/rig data and active sounds, without comparison textures/maps. The full standard check passes: Debug hosted testing completes in 211.741 s and optimized Release startup in 13.794 s. Four native house-lighting routes pass **17/17 steps / 5,038 validated frames** (defence, upstairs pursuit, cellar pressure and cutaways). The retained sprite cutaway route passes **6/6 steps / 1,712 frames** with actual texture/depth bindings. Total: **23/23 steps / 6,750 frames**. The final result-count gate confirms **three actual Release startup tests passed, zero failed/skipped** (14.932 s test interval). Thirty portable declaration/gate tests include rejection of successful commands that execute no tests or skip startup checks.

Claude’s independent review and the applicable merge gate remain open. Issue #346 additionally needs a real optimized Release recording on the baseline iPhone for frame pacing, GPU and memory. Native-Mac pixels and Simulator timing cannot complete that physical gate. No new phone installation, TestFlight upload, public App Store submission or merge is performed by this task.

Backlog triage closes #316 as completed using accepted phone feedback and the later merged #320 integration. The rejected uniform-sunset and initial candle experiments (#333/#335) close as superseded, preserving their source-bound failures and partial evidence. Sound/FX investigation #330 and unmerged implementation/review trackers remain open for their actual outstanding work.
