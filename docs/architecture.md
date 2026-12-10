# Architecture

The implementation is a Linux-only, game-specific C++20 runtime using raylib, as recorded in [ADR 0039](decisions/0039-linux-prototype.md). The [prototype plan](prototype-plan.md) records verified behaviour separately from untested hardware and performance.

## Responsibilities

| Owner | Responsibility |
| --- | --- |
| `blender/prototype/` | Saved room, doorway, actor shapes/poses and fixed camera; direct export |
| `assets/prototype/` | Generated meshes, baked images and spatial/pose metadata |
| `src/` | Input actions, fixed-step simulation, collision, grid navigation, pursuit and raylib presentation |
| `tests/` | Deterministic rule checks and runtime asset-contract tests |
| `scripts/` | Reproducible build, run, export and check entry points |

Keep one small executable and concrete systems. raylib supplies platform/rendering primitives; Lauder owns its rules and asset contract. A general editor, ECS, scripting layer, plugin framework and multiple graphics backends are outside scope.

## Simulation

Sample input into actions, advance a fixed-step simulation and render its state. Movement/contact use explicit simplified colliders exported from Blender. The enemy pursues over a small grid derived from the same spatial data and must pass through the doorway rather than through walls.

The walking surface is one horizontal plane. Height filtering allows passage below the doorway lintel; it is not ramp traversal, arbitrary triangle collision or multilevel navigation.

Simulation is independent of textures, animation frame selection and draw order. Pictures cannot award hits or define collision. Keep the first interaction bounded to movement, pursuit, a small attack/guard/dodge loop and a package-return objective. The previous combat implementation is a reference, not a wholesale port requirement. Pause and loss of window focus cancel pending input and require deliberate resumption.

## Rendering

Use a fixed orthographic camera with the same basis, scale and projection as the Blender capture. Baked colour images are unlit at runtime and map onto the corresponding pose/environment geometry. Normal depth testing and alpha rejection establish occlusion; whole-object sorting alone is insufficient at doorways and intersections.

The authored visible mesh and simplified collision representation share a source but serve different purposes. Tagged foreground upper-wall pieces hide while the hero is inside the authored room bounds; collision stays active. This bounded visibility rule is not a general cutaway system.

Blender exports directly to the runtime package. The package uses `assets/prototype/level.json` with OBJ meshes and PNG images. No runtime-resolved geometry is sent back to Blender for a second bake. Camera units, pivots, mesh transforms and sprite frames have one contract in the [asset pipeline](sprite-asset-pipeline.md).

Dynamic shadows, physical relighting, multiple floors, arbitrary camera rotation and Apple presentation machinery are outside the first slice. Their absence must not be hidden by claiming an unimplemented substitute.

## Verification

Build/simulation tests establish code behaviour. Asset tests establish package consistency. Rendered doorway traversal establishes depth, pivots and ground contact. Human play establishes readability and control. Hardware measurements establish performance only for their recorded build/workload. Keep these results separate in the [plan](prototype-plan.md).
