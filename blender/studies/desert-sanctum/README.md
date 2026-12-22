# The Buried Gate

[The Buried Gate — Isometric](the-buried-gate-isometric.png) is the art reference
for the game's starting scene. The [editable Blender file](the-buried-gate.blend)
frames the Moon Warden, Sun King and traveller in perspective at dusk.

![Isometric concept painting of the traveller approaching the two cliff guardians](the-buried-gate-isometric.png)

## Open the scene

From the repository root, fetch the scene with Git LFS and open it in Blender.

```sh
git lfs pull --include="blender/studies/desert-sanctum/**"
blender blender/studies/desert-sanctum/the-buried-gate.blend
```

The file was saved with Blender 5.3.0. It contains one scene, **The Buried Gate**,
and one perspective camera, `BG_GateCamera`. Press **F12** to
render the scene at 2000 × 1125. The textures and painting are packed. In an
Image Editor, select **The Buried Gate — Isometric** to see the painting.

## Inspect the scene

The opening view looks over the traveller towards the vaulted gate from
slightly off centre. Use the saved 16:9 frame and 43° vertical field of view
to compare with the game at startup. The game moves the camera closer and
tilts down as the traveller approaches the arch.

The footprints are depressions in the dune mesh. The two guardians, torn banners,
vault ribs and broken paving are editable geometry. The Moon Warden holds a
spear and crescent shield. The Sun King rests both hands on his sword.

Use **F12** to judge the light and colour. The solid viewport hides the dust
volumes and the objects that shape the sunlight. Cycles renders both effects.
The scene uses GPU Compute when a compatible device is enabled in Blender.

## Edit gameplay and run

Open the Outliner to reveal the hidden gameplay helpers. They stay out of the
Cycles still.

- `BG • Gameplay` contains the gold package, pickup and return markers, pass
  and vault bounds and simplified collision boxes.
- `BG_Traveller` and `BG_Sentry` contain the two actors. Edit each root to
  change its starting position. Frames 1–9 hold the idle, walk, attack and
  guard poses.
- Static visuals use `game_group`. The `ground` property identifies surfaces
  for actor height sampling. Keep the collision boxes and paving aligned with
  the visible approach.

To play changes, save the scene and run these commands from the repository root.
The export also needs the library's prepared maps and environments.

```sh
git lfs pull --include="blender/library/**,assets/buried-gate/**"
./scripts/export
./scripts/run
```

The game starts at the traveller's footprints. Retrieve the gold package
inside the arch and return to the starting point. Compare the default warm
light with `./scripts/run --lighting clear`. The real-time lighting differs
from the Cycles still.

See the [asset pipeline](../../../docs/asset-pipeline.md), [game controls](../../../README.md#run-the-game)
and [asset credits](PROVENANCE.md).
