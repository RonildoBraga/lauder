# Lauder

A small Linux game prototype in C++20 and raylib, with a fixed isometric camera and Blender-authored 3D models rendered and lit directly at runtime.

## Run the game

Open a terminal in the repository's `lauder` folder and run:

```sh
./scripts/run
```

This builds the game in `build/` and opens its window with the included 3D scene. The first build needs internet access to download the pinned dependencies. Blender is only needed to edit or export the scene; it does not need to be open to play.

You need a Linux graphical desktop, a C++20 compiler, CMake 3.24 or later, Ninja, and OpenGL/X11 development libraries. Wayland desktops need XWayland. See [build prerequisites](CONTRIBUTING.md#build-and-run) for package lists.

Collect the gold package inside the room and return to the yard exit while avoiding or defeating the enemy.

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

Closing the window also quits. Switching away from the game pauses it automatically: return to the window, release held movement/action keys, then press Escape to resume. Gamepad bindings exist but have not been tested with physical hardware; see the [full input table](docs/prototype-plan.md#input).

## Current prototype

The prototype contains one room, a doorway, a hero and a pursuing enemy. Blender owns editable geometry and poses; the runtime owns input, collision, pursuit and simulation. [ADR 0039](docs/decisions/0039-linux-prototype.md) records the Linux reset; [ADR 0040](docs/decisions/0040-full-3d-isometric.md) records the move to full 3D.

The room, movement/combat rules and package-return loop are implemented. The presentation now uses coloured 3D meshes, runtime lighting and continuous character facing; sprite images and atlas baking are removed. Validation for this conversion is tracked separately from the earlier sprite prototype. The [prototype plan](docs/prototype-plan.md) records the evidence and remaining play/hardware evaluation.

## Desert materials and lighting

Run the separate textured material demonstration with the same controls and mission:

```sh
./scripts/run --assets assets/desert-lookdev --lighting warm
```

Use `--lighting clear` for the midday comparison. This scene adds scanned stone,
sand, metal and cloth, reduced rock models, environment lighting and sun shadows.
The original coloured prototype remains available through `./scripts/run`.

The reusable Blender library is in `blender/library/`. Open
`blender/library/lookdev.blend` to inspect the matching authoring scene, or add that
directory in Blender's Asset Libraries preferences to browse its materials, rocks,
masks and lighting assets. See the [asset workflow](docs/asset-library.md) for source
verification, rebuilding, export and adding new assets. Large source files use
Git LFS; normal game builds use the committed exports.

## The Buried Gate

The [Desert Sanctum study](blender/studies/desert-sanctum/README.md) pairs one
editable Blender scene with its [isometric concept painting](blender/studies/desert-sanctum/the-buried-gate-isometric.png).
The painting guides the next art pass. The playable demo uses the one-room layout.

## Development checks

To run development checks (formatting, assets, documentation, build and tests):

```sh
./scripts/check
```

## Layout

```text
src/                 Game-specific C++ runtime
tests/               Simulation and asset-contract checks
blender/prototype/   Saved source scene and direct exporter
blender/library/     Curated desert assets, lighting and material lookdev
blender/studies/     The Buried Gate scene and isometric concept
assets/prototype/    Generated 3D meshes and spatial data
assets/desert-lookdev/ Generated textured scene and HDR lighting
scripts/             build, run, export and check entry points
docs/                Current scope, contracts and decisions
```

Use [CONTRIBUTING.md](CONTRIBUTING.md) for build and authoring instructions. The [walkthrough](docs/gameplay-script.md), [architecture](docs/architecture.md) and [asset pipeline](docs/asset-pipeline.md) define this prototype. Coding agents follow [AGENTS.md](AGENTS.md).

The previous Apple project and its authored material remain in Git at the immutable checkpoint linked from [history](docs/history/README.md).

MIT for original contributions. Dependencies retain their own licences in [THIRD_PARTY.md](THIRD_PARTY.md); see [contribution requirements](CONTRIBUTING.md#assets-and-licensing) and [historical provenance](docs/history/README.md#authored-material-and-provenance).
