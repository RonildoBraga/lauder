# Prototype plan

## Current scope and status

The maintainer authorised the C++20/raylib Linux reset on 10 December 2026: one room, a doorway, a hero and a pursuing enemy, with direct Blender export. [ADR 0039](decisions/0039-linux-prototype.md) records that assignment. The maintainer subsequently chose full 3D isometric rendering without sprites; [ADR 0040](decisions/0040-full-3d-isometric.md) records the new direction.

The full 3D conversion retains the saved scene, controls and gameplay. It replaces baked images and heading variants with coloured meshes, runtime lighting and continuous facing. On 10 December 2026, the full local `./scripts/check --render --blender` passed. After a final output-preservation guard adjustment, all eight export tests passed again with actual Blender controls. The previous sprite renderer's passes remain separate historical evidence.

The [walkthrough](gameplay-script.md) owns the short loop: collect the package in the room and return to the yard exit, avoiding or defeating the pursuer with Attack, Guard and Dodge. Walking/navigation use one horizontal plane, simplified collider boxes and a small grid. Ramps, multiple floors, a combat catalogue and a general engine framework remain outside this slice. The desert art study remains separate.

## Input

The implemented mappings feed one action path. Gamepad code is present but physical controller delivery remains untested. Mouse/touch controls are outside scope.

| Action | Keyboard | Standard gamepad |
| --- | --- | --- |
| Move | WASD or arrows | Left stick |
| Attack | F | RB / right shoulder |
| Hold Guard | Q | LB / left shoulder |
| Dodge | Space | B / right face button |
| Pause / resume | Escape | Start |
| Retry | R | A / bottom face button while paused or after outcome |
| Quit from Pause / outcome | X | — |
| Toggle sound | M | — |
| Collision/navigation overlay | F1 | — |

Movement is camera-relative. Losing window focus pauses play. Pause, Retry and controller connection changes require neutral input before gameplay commands resume; held attacks must not replay. Source inspection and automated keyboard events do not establish physical gamepad behaviour.

## Full 3D implementation acceptance

Record results against the actual version 2 assets/code. The saved Blender source must be preserved through this renderer conversion.

| Check | Required evidence / current result |
| --- | --- |
| Direct export | Pass: 26 static meshes plus nine local poses per actor; 44 mesh payloads and no sprite images or render calls. Generated package: 45 files / 1,178,180 bytes, down from 199 files / 9,604,480 bytes. These are file sizes, not GPU allocation. |
| Build and asset validation | Pass: C++ formatting, links across 13 Markdown files, Release build and both CTest executables. Negative controls cover malformed colours/normals/indices, missing meshes, incomplete/duplicate poses and retired package metadata. |
| Simulation and exported scene | Pass: simulation rules and actual exported-scene checks. Pursuit crosses the doorway; the ordinary-command mission completes in 666 frames with hero health 70 and the package returned. |
| Rendered startup / route | Pass: graphics-context startup loads 26 static visual owners; full 3D replay completes in 666 frames. Startup, doorway and package views were inspected for lit models, depth, ground contact and cutaway; outcome/restore checked separately. |
| Continuous facing | The runtime uses continuous facing with model/normal transforms rather than heading selection. The shader contract was independently checked against pinned raylib, and the rendered route was inspected at different actor orientations. Physical analog-controller input remains untested. |
| Keyboard path | Pass: synthetic events through actual raylib polling exercise movement, Pause, held/opposing-input suppression, fresh attack/movement and Retry. This is not a physical keyboard or manual focus-loss test. |
| Source authoring/publication | Pass: all eight export-contract tests with the three actual Blender controls enabled. Coverage includes geometry/collision/material edits, camera independence, nine pose origins, smooth/reflected normals, material overrides and safe publication. Canonical source remains byte-identical. |

## Desert library implementation acceptance

The maintainer accepted the curated asset and rendering pipeline on 10 December 2026
([ADR 0041](decisions/0041-desert-material-library.md)). The first kit now includes
six CC0 material families, two HDRIs and one scanned rock family, with pinned sources
and provenance. The reusable workflow is in [asset library](asset-library.md).

| Check | Evidence |
| --- | --- |
| Intake | Nine assets / 30 original files; official file-index checksums and recorded SHA-256, source, licence, author, physical scale and image conventions. Source verification and nine intake tests pass. |
| Reusable Blender kit | 14 asset-marked datablocks with embedded previews: six materials, three rock LODs, two worlds and three original masks. Rock LODs contain 10,000 / 3,500 / 900 triangles; portable dependencies and UVs verified. |
| Preparation and size | Source maps preserved. 22 image derivatives use 1K / 8-bit maps for the runtime comparison. Final playable package: 25 files / 59,928,670 bytes; four GLB visibility owners, 18 actor poses and two HDR environments. This is disk size, not GPU allocation. |
| Export contract | Nine material export tests pass with actual Blender enabled. Covers source/catalog/exporter receipts, embedded textures, failed UV edits, source preservation, unrelated files and failed publication. |
| Runtime validation | All three CTest executables pass, including bounded GLB/HDR/material negative controls. Formatting and document links pass. |
| Render and gameplay | Clear/warm startup captures inspected against Blender: matching camera and geometry, visible texture/normal response, reflections and sun shadows. Normal-map orientation, nearest-filter stippling and shadow acne were corrected before acceptance. Warm replay completes in 666 frames, hero health 70, enemy defeated and package returned. Pickup disappearance and cutaway inspected. |
| Regression | Full `scripts/check --render --blender` passes: original prototype startup, synthetic keyboard path, mission and saved-source controls also pass. Canonical `prototype.blend` remains byte-identical. |
| Separate desert study | Both HDR lighting comparisons and a 35°/45° orthographic view were rendered on OptiX. The [finished guardian study](../blender/studies/desert-sanctum/README.md) includes the editable scene and three final renders. Earlier versions and scratch captures remain local. |

This proof uses the existing room route, not the large desert monument as a playable
level. Blender uses Standard display mapping in lookdev and AgX in the separate
study; the game uses Reinhard. Environment convolution, shadows and indirect light
are real-time approximations, so camera/material agreement is not pixel parity.

## GPU verification

On 10 December 2026, NVIDIA process monitoring observed the actual `lauder` replay as a hardware graphics process on an RTX 3080, and that same process completed the mission successfully. This establishes GPU rendering, not a sustained frame-time or efficiency benchmark. Gameplay simulation and Blender geometry export remain CPU work. Local process evidence is kept in ignored scratch storage.

The separate desert Blender study was also checked: its viewport used NVIDIA graphics, but Cycles was initially set to CPU. The local study and user device preferences were switched to OptiX GPU rendering, and an actual test render completed with process-specific compute activity. This does not change the game's saved source scene or add machine-specific settings to the repository. Other saved Blender scenes may retain their own CPU/GPU setting.

The material pipeline was measured again on 10 December 2026 using a Release build,
GCC 16.2.1, Core i7-12700F and RTX 3080 with NVIDIA driver 620.85.02. Each preset ran
18,000 static-startup frames after 60 warmup frames in a visible window. The tiling
desktop supplied an actual 874×1390 framebuffer; these are not 1280×800 results.

| Preset | CPU wall mean / p95 | GPU mean / p95 | Renderer load |
| --- | --- | --- | --- |
| Clear | 0.358 / 0.690 ms | 0.072 / 0.077 ms | 1.31 s |
| Warm | 0.347 / 0.695 ms | 0.070 / 0.074 ms | 1.29 s |

CPU timing includes present and waiting for GPU completion. GPU time uses completed
OpenGL timer queries around shadows, scene and HUD. Process-specific NVIDIA monitoring
observed graphics activity and approximately 395 MiB framebuffer allocation; the
renderer estimates 232.5 MiB for its textures. It loads 29,012 triangles across all
meshes/poses, not that many unique submitted triangles per frame. Initial hidden-window
CPU timings were discarded. These short static measurements establish a baseline,
not a wider-world, thermal or moving-gameplay performance guarantee.

The enhanced study's actual 1600×900 Cycles renders used OptiX GPU, with process-specific
compute activity observed. Library thumbnails and both matching lookdev comparisons
also rendered on OptiX. No machine-specific device preference is added to the repository.

## Previous Linux evidence

The sprite implementation at [24415de](https://github.com/RonildoBraga/lauder/tree/24415de798940f29bb9891f92153c1d92f94ac14) passed local build, Blender export, simulation, rendered replay and synthetic keyboard checks. Its GitHub Actions check passed on `da75e4e` ([run](https://github.com/RonildoBraga/lauder/actions/runs/48473132296)). The maintainer reported “it works” and authorised merging PR #364 as the primary project. Those results belong to the earlier implementation; the [historical plan](https://github.com/RonildoBraga/lauder/blob/24415de798940f29bb9891f92153c1d92f94ac14/docs/prototype-plan.md) preserves details.

## Follow-up evaluation

Detailed human feedback on the full 3D doorway route, physical gamepad delivery, manual desktop focus transitions, audio audition and sustained hardware performance remain open. Synthetic keyboard events are not a physical-device test, and an automated mission is not evidence of enjoyment.

The version 2 prototype retains opaque colours; the separate version 3 proof adds
textured/PBR materials, environment lighting and dynamic sun shadows. Arbitrary
Blender graphs and the full monument are not automatically game-ready. Pose samples
remain discrete and skeletal animation remains unimplemented. Short recorded
benchmarks do not establish sustained performance, wider-world budgets or Cycles parity.

Use further play of the short route to identify a concrete need before adding content. Build products, captures and private machine details remain outside public source. Report hosted CI separately from local checks.

## Preservation

The previous main tree remains at `def15c97a360c7e94546c60b65a1f748a02df44b`, also named by the pushed tag `milestone/apple-before-linux-2026-12-10`; see [history](history/README.md). Unrelated issues, PRs, branches and worktrees remain untouched. Their old test results and review requests are historical context, not acceptance of the new runtime.
