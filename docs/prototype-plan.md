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

## GPU verification

On 10 December 2026, NVIDIA process monitoring observed the actual `lauder` replay as a hardware graphics process on an RTX 3080, and that same process completed the mission successfully. This establishes GPU rendering, not a sustained frame-time or efficiency benchmark. Gameplay simulation and Blender geometry export remain CPU work. Local process evidence is kept in ignored scratch storage.

The separate desert Blender study was also checked: its viewport used NVIDIA graphics, but Cycles was initially set to CPU. The local study and user device preferences were switched to OptiX GPU rendering, and an actual test render completed with process-specific compute activity. This does not change the game's saved source scene or add machine-specific settings to the repository. Other saved Blender scenes may retain their own CPU/GPU setting.

## Previous Linux evidence

The sprite implementation at [24415de](https://github.com/RonildoBraga/lauder/tree/24415de798940f29bb9891f92153c1d92f94ac14) passed local build, Blender export, simulation, rendered replay and synthetic keyboard checks. Its GitHub Actions check passed on `da75e4e` ([run](https://github.com/RonildoBraga/lauder/actions/runs/48473132296)). The maintainer reported “it works” and authorised merging PR #364 as the primary project. Those results belong to the earlier implementation; the [historical plan](https://github.com/RonildoBraga/lauder/blob/24415de798940f29bb9891f92153c1d92f94ac14/docs/prototype-plan.md) preserves details.

## Follow-up evaluation

Detailed human feedback on the full 3D doorway route, physical gamepad delivery, manual desktop focus transitions, audio audition and sustained hardware performance remain open. Synthetic keyboard events are not a physical-device test, and an automated mission is not evidence of enjoyment.

The current material subset transfers opaque colours, not Blender shader graphs or the desert study's scanned surfaces. Pose samples are discrete. Dynamic shadows, textured/PBR materials and skeletal animation remain unimplemented. Measure frame/resource behaviour on a recorded workload before making performance or offline-render-quality claims.

Use further play of the short route to identify a concrete need before adding content. Build products, captures and private machine details remain outside public source. Report hosted CI separately from local checks.

## Preservation

The previous main tree remains at `def15c97a360c7e94546c60b65a1f748a02df44b`, also named by the pushed tag `milestone/apple-before-linux-2026-12-10`; see [history](history/README.md). Unrelated issues, PRs, branches and worktrees remain untouched. Their old test results and review requests are historical context, not acceptance of the new runtime.
