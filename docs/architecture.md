# Architecture

The game is a Linux-only, game-specific C++20 runtime using raylib. [ADR 0039](decisions/0039-linux-prototype.md) owns platform/scope; [ADR 0040](decisions/0040-full-3d-isometric.md) selects full 3D rendering from a fixed isometric view. The [prototype plan](prototype-plan.md) separates verified behaviour from outstanding hardware and play evaluation.

## Responsibilities

| Owner | Responsibility |
| --- | --- |
| `blender/prototype/` | Saved room, doorway, material colours, actor shapes/poses and fixed camera; direct export |
| `assets/prototype/` | Generated coloured meshes and spatial/pose metadata |
| `blender/library/` | Curated source assets, reusable Blender catalog, material lookdev and exporter |
| `assets/desert-lookdev/` | Generated GLBs, actor poses and two HDR lighting presets |
| `src/` | Input actions, fixed-step simulation, collision, grid navigation, pursuit and lit 3D presentation |
| `tests/` | Deterministic rule checks and runtime asset-contract tests |
| `scripts/` | Reproducible build, run, export and check entry points |

Keep one small executable and concrete systems. raylib supplies platform/rendering primitives; Lauder owns its rules and asset contract. A general editor, ECS, scripting layer, plugin framework and multiple graphics backends are outside scope.

## Simulation

Sample input into actions, advance a fixed-step simulation and render its state. Movement/contact use explicit simplified colliders exported from Blender. The enemy pursues over a small grid derived from the same spatial data and must pass through the doorway rather than through walls.

The walking surface is one horizontal plane. Height filtering allows passage below the doorway lintel; it is not ramp traversal, arbitrary triangle collision or multilevel navigation. Full 3D rendering does not change that gameplay scope.

Simulation is independent of materials, animation pose selection and draw order. Visuals cannot award hits or define collision. The interaction consists of movement, pursuit, a small attack/guard/dodge loop and a package-return objective. Pause and loss of window focus cancel pending input and require deliberate resumption.

## Rendering

Use the fixed orthographic camera authored through Blender scene properties. Draw actual coloured 3D meshes with ambient and directional diffuse lighting and normal depth testing. Mesh normals transform with actor facing. Lighting is computed at runtime; there are no baked sprites, atlases or alpha-cutout sprite shaders.

The prototype uses simple per-face material colours and nine sampled local pose meshes per actor. Models turn continuously at runtime instead of selecting one of eight baked headings. Pose samples remain discrete; no skeletal animation or pose interpolation is implied.

Authored visible meshes and simplified colliders share a source but serve different purposes. Tagged foreground upper-wall pieces hide while the hero is inside the authored room bounds; collision stays active. This bounded visibility rule is not a general cutaway system.

Blender exports `assets/prototype/level.json` and coloured OBJ meshes directly. The bounded loader validates this versioned subset before graphics upload. Camera units, local origins, transforms, materials and poses follow the [asset contract](asset-pipeline.md). No runtime-resolved geometry is returned to Blender, and export does not render images.

The separate version 3 material proof adds opaque metallic/roughness GLBs, linear
normal/roughness/metallic/AO maps, diffuse environment lighting from nine spherical
harmonic coefficients, seven GGX-filtered reflection levels and a directional sun
with a 2048-pixel shadow map. Image-based lighting comes from the selected HDRI;
the explicit sun uses the matched source direction. The scene offers clear/warm
presets. Version 2 retains its simpler coloured shader.

The PBR path converts base-colour textures to linear values before filtering and
uses a UV-derivative tangent frame with the glTF normal convention. Reinhard display
mapping and low-resolution environment convolution are explicit approximations;
they do not reproduce Cycles global illumination or arbitrary Blender nodes.
Multiple floors, skeletal animation and player-controlled camera rotation remain
outside this implementation. See the [asset library workflow](asset-library.md).

## Verification

Build/simulation tests establish code behaviour. Asset tests establish package consistency and source-derived geometry/materials. Rendered doorway traversal establishes occlusion, local origins and ground contact; actor turning checks lighting under rotation. Human play establishes readability and control. Hardware measurements establish performance only for their recorded build/workload. Keep these results separate in the [plan](prototype-plan.md).
