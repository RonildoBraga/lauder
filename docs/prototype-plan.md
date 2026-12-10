# Prototype plan

## Current scope and status

The maintainer authorised the C++/raylib Linux reset on 10 December 2026: one room, a doorway, a hero and a pursuing enemy, with direct Blender export. [ADR 0039](decisions/0039-linux-prototype.md) records the exact assignment and preservation boundary.

The C++20 runtime, saved Blender scene, generated package and build/check commands are implemented. On 10 December 2026, `./scripts/check --render --blender` passed the complete local prototype check, including actual rendering and direct-export controls. The Linux GitHub Actions check also passed on `da75e4e` ([run](https://github.com/RonildoBraga/lauder/actions/runs/48473132296)).

The maintainer confirmed “it works” in project chat on 10 December 2026 (no public permalink). This establishes basic local operation. It does not specify which controls or mission steps were exercised; detailed play feedback and hardware measurements remain follow-up work.

The maintainer then designated this Linux implementation as the primary project and authorised merging [PR #364](https://github.com/RonildoBraga/lauder/pull/364) into `main`. [ADR 0039](decisions/0039-linux-prototype.md#assignment) records that decision. The previous Apple implementation remains historical material.

The [walkthrough](gameplay-script.md) owns the short loop: collect the package in the room and return to the yard exit, avoiding or defeating the pursuer with Attack, Guard and Dodge. Walking/navigation use one horizontal plane, simplified collider boxes and a small grid. Ramps, multiple floors, a combat catalogue, further art and a general engine framework are outside this slice.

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

## Implementation acceptance

These checks establish the assigned prototype. Record results against the actual assets/code; historical Apple results do not transfer.

| Check | Evidence and current result |
| --- | --- |
| Direct export | Saved Blender 5.3.0 scene produces JSON, OBJ meshes and PNG sprites without the runtime. All nine export-contract tests pass with `--blender`; ordinary checks run six and explicitly skip the three Blender controls. |
| Build | Release build with GCC 16.2.1, C++20 and pinned raylib 5.5 passes. A staged CMake installation also starts from an unrelated working directory. |
| Simulation | Six behavioural groups pass: doorway/corner clearance, movement/height filtering, committed attack, Guard/Dodge/Pause/Retry, mission/pursuit and fixed-step cadence. |
| Actual exported scene | Collision and doorway path, malformed/missing package rejection and the ordinary-command mission pass. Pursuit crosses the doorway; the enemy is defeated and the package returned in 666 frames with hero health 70. This is simulation evidence. |
| Rendered startup / route | Actual graphics-context startup loads 26 visual owners. Rendered replay passes in 666 frames: doorway pursuit, defeated enemy, recovered/returned package and hero health 70. Startup, doorway, package and return captures were inspected for sprite/mesh agreement and cutaway restoration. |
| Keyboard path | Synthetic events enter raylib's actual key-state/polling path. Movement, Pause, held-F suppression, opposing A+D neutral-release handling, fresh attack/movement and Retry pass. This is not a physical keyboard or manual focus-loss test. |
| Source authoring/publication | Real Blender controls pass for temporary source edits changing both visual/collision data, actor origin/pose/privacy handling and refusal to overwrite unrelated output. The canonical scene is preserved. |
| Maintainer local check | The maintainer reported “it works” after running the prototype. No detailed control, mission or performance results were supplied. |

The successful run includes C++ formatting, link checks across 12 Markdown files and both CTest executables (simulation and actual exported scene), followed by the opt-in Blender controls and rendered checks. See [CONTRIBUTING](../CONTRIBUTING.md#validation) for commands, prerequisites and interpretation.

Build products, captures and private machine details remain outside public source. The configured GitHub workflow is not itself a remote CI result. Report failures and limitations alongside passes.

## Follow-up evaluation

Basic local operation is confirmed. Detailed feedback on doorway readability, movement, pursuit and the package-return loop remains open, along with physical control checks, manual desktop focus transitions, audio audition and sustained hardware performance.

Use further play of this short route to identify a concrete gameplay need before adding content. Measure frame/resource behaviour on a recorded hardware workload before making sustained-performance claims. Dynamic actor shadows and physical relighting remain unimplemented.

## Preservation

The previous main tree remains at `def15c97a360c7e94546c60b65a1f748a02df44b`, also named by the pushed tag `milestone/apple-before-linux-2026-12-10`; see [history](history/README.md). Unrelated issues, PRs, branches and worktrees remain untouched. Their old test results and review requests are historical context, not acceptance of the new runtime.
