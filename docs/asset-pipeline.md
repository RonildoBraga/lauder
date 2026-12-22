# Direct Blender 3D asset pipeline

## One editable source

[The Buried Gate](../blender/studies/desert-sanctum/README.md) owns the scene,
actors, camera and spatial markers. Edit and save `the-buried-gate.blend`, then
run the following commands from the repository root.

```sh
./scripts/export
./scripts/run
./scripts/run --lighting clear
```

The exporter reads the saved file in background Blender. Normal game builds
load the committed `assets/buried-gate/` package directly. Keep edits in the
Blender source and regenerate the package as a unit.

## Geometry and movement

One Blender unit is one metre. World positions map from Blender `(x, y, z)`
to runtime `(x, z, -y)`. The opening camera, `BG_GateCamera`, uses perspective
with a 43° vertical field of view at 16:9. Keep it upright with zero roll and
no lens shift. Set the camera object's `focus_distance` custom property to
the positive distance in metres from the camera to its target along the view
axis. Aim down and towards the gate along Blender’s positive Y direction.
Keep the package farther along that axis than the traveller’s spawn.
The game moves the camera from this starting position during play.

- Use `game_group` to assign static objects to `sand`, `cliff`, `gate`,
  `approach`, `sun`, `moon`, `standards`, `fire` or `package`. The package has its own group so
  pickup can remove it. Parent all its meshes to the goal marker.
- The exporter samples objects tagged `ground` on a 10 cm grid over the playable
  bounds. The runtime interpolates heights for actor placement on sand and
  paving. Collision and navigation use horizontal positions on this one surface.
- The `BG • Gameplay` collection holds `game_marker` objects for the pass,
  vault, axis-aligned obstacles, goal and exit. Scale unit cube empties to
  adjust bounds. Set display size on the goal and exit empties to change their
  trigger radii. Check passage below the arch when editing the piers or lintel.
- The `BG_Traveller_Root` and `BG_Sentry_Root` objects set the spawns. Each
  actor has nine local pose samples on frames 1–9, in order of idle, four
  walk samples, three attack samples and guard. The renderer selects a pose
  and turns it continuously to match facing.

## Version 5 package

`level.json` identifies the generator as `lauder-buried-gate-v5`. It supplies
the camera, bounds, terrain, collision boxes, spawns, objectives, visual
groups, pose references and lighting. Keep file references relative.

The `camera` entry contains `projection` set to `perspective`, `position` and
`target` in runtime coordinates, the render `aspect` (width divided by height)
and `vertical_fov` in degrees. The exporter reads the evaluated camera frame
so changes to the lens and sensor fit carry through to the opening view.

The exporter reduces dense static geometry and builds UVs and tangents from
world-space surfaces. Each group becomes a GLB with opaque metallic/roughness
materials. Set the Blender viewport colour for plain surfaces. For mapped
materials, `runtime_texture` selects `sand_01` or `sandstone_cracks` from the
[desert library](asset-library.md). Base colour uses sRGB. Roughness, metallic
and tangent-space normals use linear data. The GLBs embed their textures.

Actor OBJ meshes carry local positions, colour, normals and triangular faces.
The local axes map to `(-x, z, y)` so both actors face game +Z before rotation.
Neither the Blender file nor its packed concept painting is loaded by the game.

The scene's `lighting_json` supplies the warm and clear presets. Each combines
a prepared HDR environment with an explicit sun. The low warm sun casts
shadows across the sand, approach and actors. The clear sun covers the whole
scene. Set `game_light` on up to 12 point or spot lights. Both presets use
the two hearths and vault point light. The warm preset also uses the selected
spotlights. The `fire` group gets its glow in the game shader.

Blender's authored sky, dust volumes, flags and shader nodes require deliberate
translation for the real-time renderer. Compare the game at startup with a
Cycles render at the same aspect ratio to judge the result.

## Publication and checks

Use `./scripts/export --output .local/gate-preview` to test a separate package,
then play it with `./scripts/run --assets .local/gate-preview`. The exporter also
accepts `--source` to select a saved copy of the scene. It records SHA-256 hashes
for the source, exporter modules, catalog and generated payloads. It stages the
complete export before replacing the package and refuses unrelated files.
Missing files, unresolved LFS pointers and invalid geometry must fail clearly.
Verify the [walkthrough](gameplay-script.md) after changing either geometry
or markers. Inspect rendered ground contact, occlusion and package pickup.

Run `./scripts/check --render --blender` for the extended checks. Keep current
evidence in the [prototype plan](prototype-plan.md). Preserve [scene credits](../blender/studies/desert-sanctum/PROVENANCE.md)
and [historical asset terms](history/README.md#authored-material-and-provenance).
