# Lauder

Lauder is a small C++20 and raylib game for Linux. It opens at **The Buried Gate**,
a desert pass watched over by two stone guardians. Follow the broken paving to
the arch, collect the gold package inside and return to the footprints in the
sand. Evade the sentry or fight your way back.

## Run the game

Start the game from the repository root.

```sh
./scripts/run
```

This builds in `build/` and opens The Buried Gate in warm light. The first build
downloads pinned dependencies. You can play without Blender. For midday light,
run `./scripts/run --lighting clear`.

If your checkout has Git LFS pointers in place of the models or lighting files,
use Git LFS to fetch the game package before launching.

```sh
git lfs pull --include="assets/buried-gate/**"
```

You need a Linux graphical desktop, a C++20 compiler, CMake 3.24 or later, Ninja
and OpenGL/X11 development libraries. Wayland desktops need XWayland. See
[build prerequisites](CONTRIBUTING.md#build-and-run) for package lists.

| Action | Key |
| --- | --- |
| Move | WASD or arrow keys |
| Attack | F |
| Guard | Hold Q |
| Dodge | Space |
| Pause / resume | Escape |
| Restart the run | R |
| Toggle sound | M |
| Show collision/navigation | F1 |
| Quit from Pause or an outcome screen | X |

Closing the window also quits. Switching away pauses play. Return to the window,
release held movement and action keys, then press Escape to resume. See the
[full input table](docs/prototype-plan.md#input) for gamepad bindings. Physical
controller testing remains open.

## The Buried Gate

The perspective camera looks over the traveller towards the arch. As you
approach the gate, the camera moves closer and tilts down to show the path
back to the footprints. Its heading stays steady so the movement keys
keep the same directions throughout the trip.

The [editable Blender scene](blender/studies/desert-sanctum/README.md) defines
the opening view. The [isometric concept painting](blender/studies/desert-sanctum/the-buried-gate-isometric.png)
guides the art. See the [prototype plan](docs/prototype-plan.md) for validation
and remaining play tests.

## Development

- Edit the saved scene in Blender and run `./scripts/export` to update
  `assets/buried-gate/`. The [asset pipeline](docs/asset-pipeline.md) describes
  the export and the [desert library](docs/asset-library.md) supplies reusable assets.
- Run `./scripts/check` for the build, tests, formatting, assets and document links.
  See [CONTRIBUTING.md](CONTRIBUTING.md) for rendering and Blender checks.
- Read the [walkthrough](docs/gameplay-script.md), [architecture](docs/architecture.md)
  and [decisions](docs/decisions/README.md) for scope and design. Coding agents
  follow [AGENTS.md](AGENTS.md).

Original contributions use MIT. See [third-party notices](THIRD_PARTY.md),
[scene credits](blender/studies/desert-sanctum/PROVENANCE.md) and
[contribution requirements](CONTRIBUTING.md#assets-and-licensing). The
[history index](docs/history/README.md) preserves the previous Apple project
and authored material at immutable checkpoints.
