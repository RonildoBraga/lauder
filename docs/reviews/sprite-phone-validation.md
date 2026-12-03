# Sprite candidate phone validation

**Codex — implementer / device checks, 3 December 2026.** The maintainer authorised these checks: “My phone is connected and unlocked. Go ahead and run the shadow and performance checks, and check CI and Claude’s latest feedback on PR #356.” (project chat, 3 December 2026; no public permalink). This report measures signed normal optimized Release source `837eb1bb5856db90ed0b7610b976669b09ea0faf`, before the subsequent review fixes. It is not validation of a later atlas or a new TestFlight upload.

## Installed candidate and data

The iPhone 13 Pro Max runs iOS 27.2.1. Lauder was installed directly with development signing as 0.1.0 (60), with no renderer, comparison or playtest launch flags. The canonical 13 atlas pages, three manifests and actor field were verified in the signed payload. The actor field SHA-256 is `9f8031e85281ffe5d3058ad8cd86c23a9b64cc6f83c654c8024bff7c94e60a9d`.

Before updating, Documents and Library/Preferences were copied and hashed. All 12 pre-existing files were byte-identical after installation and before launch, with no additions. The app was not uninstalled or reset. This verifies those locations, not every possible data location. The direct development install is separate from the latest native TestFlight build 60.

## Shadow controls

A separate signed fixture used the same Swift source, checker texture and Info.plist as the Simulator controls. The closed lit caster is 2 cm above a closed floor slab, viewed by the fixed orthographic camera. Each of six modes has two captures and a fresh scene/component receipt. The source SHA-256 is `2ac641037d6d4aaefca6849e49ac2dcadf357f919d2f39066a11903645ac0437`.

| Off/on pair | Strong warm-floor changes | Full 3 × 3 floor neighborhood | Full 5 × 5 floor neighborhood |
| --- | ---: | ---: | ---: |
| Ordinary directional shadow, lit floor | 1,278 | 1,010 | 741 |
| Grounding shadow, lit floor | 403 | 197 | 7 |
| Grounding shadow, unlit floor | 0 | 0 | 0 |

Every strong receiver change in the positive controls is darkening. Both independent comparisons agree; off/off and on/on stability differences are zero. The unlit-grounding pair is pixel-identical across the complete normalized images, not just the receiver mask. Actual receipts verify the changed grounding component, receiver material, active models and unchanged geometry/camera.

All 12 raw phone PNGs are 2778 × 1284, eight bits per component. Separate sRGB analysis copies, hashes and source/component receipts are retained privately; raw captures remain unchanged. No 16-to-8-bit quantization was needed. The result establishes a lit-floor positive control and a bounded unlit-floor negative in this virtual RealityView. It does not establish platform-wide API failure or a production actor-shadow implementation. A subsequent [Simulator material study](sprite-only-migration.md#near-contact-shadow-follow-up) tests an emissive PBR receiver and a closed UnlitMaterial caster; those are not phone results. Production alpha-cutout casters, stacked floors and receiver opt-outs remain unverified.

## Performance recording

Game Performance Overview, Activity Monitor and Thermal State recorded the actual optimized Release app on the wired phone. The maintainer reported **“Ready; phone feels cool”**, kept brightness unchanged as requested, and subsequently confirmed **“Completed the route; felt smooth”** for outside, ground, upper and cellar exploration with combat/Retry permitted.

Instruments could not attach by the already-running PID or name. Those failed setup attempts produced no performance result. Launching the exact bundle through Instruments succeeded; its new process was independently read back through CoreDevice and matched to the trace. Actual start was detected through a Darwin notification. The original target snapshot and separate post-launch PID proof are retained rather than rewriting the requested PID.

The trace covers 121.144859 seconds. A conservative invitation timestamp is 22.511570 seconds after trace start; the first interval is not claimed as confirmed traversal. The invited tail is 98.633289 seconds. The maintainer's route confirmation is separate from trace inference.

| Metric | Whole recording | After invitation |
| --- | ---: | ---: |
| Recorded duration | 121.145 s | 98.633 s |
| Displayed frames, one Lauder Metal layer | 7,114 | 5,916 |
| Weighted displayed frame rate | 59.996 fps | 59.996 fps |
| Display interval p95 | 16.668 ms | 16.668 ms |
| Intervals over 20 ms | 0 | 0 |
| GPU active mean / p95 | 8.276 / 9.810 ms | 8.286 / 9.804 ms |
| Estimated app-layer GPU active/display ratio | 49.650% | 49.713% |
| Sampled physical-footprint maximum | 447.986 MiB | 418.924 MiB |
| Reported process peak footprint | 454.893 MiB | 454.893 MiB |
| Metal device allocated size | 337.656 MiB | 337.656 MiB |
| Device thermal state | Fair throughout | Fair throughout |

Actual formatted metric labels were checked before interpreting units. GPU active time is GPU work, not display interval or input latency. The ratio is an estimate for this app layer, not whole-device GPU utilization. Process high-water metrics can include launch; sampled footprint is separate. Metal allocation and process footprint overlap and must not be added. Frame samples are filtered by the independently verified process and kept per layer.

## Limits and next work

No Serious transition occurred during this short recording, but it began Fair rather than Nominal. The phone's cool feel is a human report, not a measured cold baseline. Exact brightness, automatic-brightness state, charging state and room temperature were not independently measured. The phone was wired and profiled. This is neither a matched native comparison nor proof of lower power or sustained thermal safety.

The recording supports smooth frame pacing for this confirmed workload. It does not verify every touch/controller/lifecycle case, all scenes or extended-session performance. Later producer/colour fixes must retain their own source and asset attribution. Dynamic actor shadows remain unimplemented. [Issue #355](https://github.com/RonildoBraga/lauder/issues/355) tracks remaining work and [PR #356](https://github.com/RonildoBraga/lauder/pull/356) tracks review fixes. No merge, archive, TestFlight upload or public App Store submission is part of these checks.
