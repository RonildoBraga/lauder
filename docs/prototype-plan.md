# Prototype plan

## Current scope and status

[The Buried Gate](../blender/studies/desert-sanctum/README.md) is the only
playable scene, following [ADR 0042](decisions/0042-buried-gate.md). The
[perspective camera](decisions/0043-perspective-camera.md) starts behind the
traveller and moves closer as the traveller approaches the two guardians. The
[walkthrough](gameplay-script.md) takes the traveller past one sentry to collect
a package under the arch and back to the footprints.

Keep the C++20/raylib Linux runtime, direct Blender export, full 3D rendering
and the [reusable desert library](asset-library.md). Movement and pursuit use
one surface with sampled terrain heights. Multiple floors, a larger world
and a general engine framework remain outside this slice.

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

## The Buried Gate acceptance

The local Linux Release build passed `./scripts/check --render --blender`.
The checks covered the saved Blender 5.3 scene, version 5 package, catalogue
sources, three CTest groups and synthetic keyboard events through raylib.
Editing a scratch copy changed its actor pose, camera and collision data.
Failed exports preserved the previous package.

At 1280 × 720, warm and clear startup frames showed the traveller at the end
of the footprints. Both replays showed the sentry crossing onto the paving
and the traveller standing under the arch after pickup. The package disappeared
and the return marker appeared on the sand. Both replays completed in 1,038
frames with 70 health. A separate CMake install opened the same scene from
outside the source tree without an asset override.

The Blender opening and the game use a 43° vertical field of view at 16:9.
Projection tests sample the walkable area and check that both objectives and
the traveller stay in frame as the camera tracks. Rendered checks included
960 × 720, 1280 × 720, 1680 × 720 and 960 × 1200 windows. Outside the 4:3 to
2:1 range the game adds borders to keep the edge of the scenery out of view.

## GPU verification

Use [process-specific monitoring](../CONTRIBUTING.md#gpu-rendering) for the game
and check Blender viewport and Cycles separately. Record the build, GPU,
framebuffer size, preset and workload with any timing results. A static
startup benchmark only measures that view.

## Follow-up evaluation

Evaluate whether a player can recognise the sentry, find the package and return
without debug overlays. Physical gamepad delivery, manual desktop focus changes,
audio audition and sustained gameplay performance need separate checks. Keep
scratch captures and private machine details out of source. Report hosted CI
separately from local checks.

## Previous Linux evidence

The [earlier 3D validation record](https://github.com/RonildoBraga/lauder/blob/43ef2a0b85351ed1c353cb0609550279d829f1a5/docs/prototype-plan.md)
preserves source and runtime checks, GPU measurements and library acceptance
before The Buried Gate became playable.

The sprite implementation at [24415de](https://github.com/RonildoBraga/lauder/tree/24415de798940f29bb9891f92153c1d92f94ac14) passed local build, Blender export, simulation, rendered replay and synthetic keyboard checks. Its GitHub Actions check passed on `da75e4e` ([run](https://github.com/RonildoBraga/lauder/actions/runs/48473132296)). The maintainer reported “it works” and authorised merging PR #364 as the primary project. Those results belong to the earlier implementation; the [historical plan](https://github.com/RonildoBraga/lauder/blob/24415de798940f29bb9891f92153c1d92f94ac14/docs/prototype-plan.md) preserves details.

## Preservation

The previous main tree remains at `def15c97a360c7e94546c60b65a1f748a02df44b`, also named by the pushed tag `milestone/apple-before-linux-2026-12-10`; see [history](history/README.md). Unrelated issues, PRs, branches and worktrees remain untouched. Their old test results and review requests are historical context, not acceptance of the new runtime.
