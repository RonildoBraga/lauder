# Architecture

Lauder uses C++20 and raylib on Linux. [ADR 0039](decisions/0039-linux-prototype.md)
sets the platform and gameplay scope, [ADR 0040](decisions/0040-full-3d-isometric.md)
selects full 3D and [ADR 0042](decisions/0042-buried-gate.md) selects the scene.

## Responsibilities

| Owner | Responsibility |
| --- | --- |
| `blender/studies/desert-sanctum/` | Editable Buried Gate scene, actor poses, gameplay markers, camera and concept painting |
| `blender/library/` | Approved source assets, Asset Browser catalog, map derivatives and lighting environments |
| `assets/buried-gate/` | Generated geometry, terrain samples, spatial data, poses and lighting |
| `src/` | Action mapping, simulation, navigation, combat, audio and 3D rendering |
| `tests/` | Simulation, source, package and rendering checks |
| `scripts/` | Build, play, export, source verification and validation commands |

Keep one small executable. raylib supplies platform and rendering primitives.
Lauder owns gameplay and the [asset contract](asset-pipeline.md).

## Simulation

Sample devices into one set of actions. Advance simulation at 120 Hz and draw
its state. Pause and focus loss cancel pending input and require deliberate
resumption. The [input contract](prototype-plan.md#input) covers held controls
and controller changes.

The traveller and sentry move in the XZ plane. Collision and grid navigation
share the exported bounds and axis-aligned obstacles. Height filtering leaves
the arch passable below the lintel. The loader checks that the sentry can reach
the traveller and that the package and return point are accessible.

The renderer samples ground height below each actor so feet follow the dunes
and paving. The simulation still has a single walkable layer. Visual triangles,
pose changes and visibility never alter pursuit, collision or hit decisions.

## Rendering

Blender defines the opening perspective view. The renderer moves the camera
closer and pitches it down as the traveller approaches the arch. The heading
stays fixed so camera-relative movement uses the same ground directions
throughout the mission. [ADR 0043](decisions/0043-perspective-camera.md)
records the camera choice.

Static geometry uses GLBs. The renderer selects a local pose mesh for each actor
and rotates the mesh and normals continuously with facing. Depth testing
handles overlap. The package disappears on pickup.

The opaque metallic/roughness shader uses linearised base colour, data maps and
a UV-derived tangent frame for normal maps. The selected HDR environment
supplies diffuse lighting and filtered reflections. The directional sun casts
shadows. Selected point lights and spotlights come from Blender. The game applies Reinhard display mapping. Cycles lighting, volumes
and arbitrary Blender shader graphs have no automatic runtime equivalent.

## Verification

Simulation tests cover rules. Asset tests check package consistency and
source-derived geometry. Inspect a rendered approach, entry and return to
judge occlusion and ground contact. Record human play feedback and measured
performance separately in the [prototype plan](prototype-plan.md).
