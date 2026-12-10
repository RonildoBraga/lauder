# Lauder

A small Linux game prototype in C++20 and raylib, with a fixed isometric camera and Blender-authored 3D geometry presented through baked sprites.

## Current work

The authorised reset is one room, a doorway, a hero and a pursuing enemy. Its purpose is to prove direct Blender export, grounded movement and correct sprite occlusion before expanding the game. Blender owns editable geometry and poses; the runtime owns input, collision, pursuit and simulation. [ADR 0039](docs/decisions/0039-linux-prototype.md) records the decision.

The Linux implementation is being built. A working build, rendered route, controller support and performance are not yet claimed. The [prototype plan](docs/prototype-plan.md) records verification and the next gate.

## Layout

```text
src/                 Game-specific C++ runtime
tests/               Simulation and asset-contract checks
blender/prototype/   Saved source scene and direct exporter
assets/prototype/    Generated runtime data and sprites
scripts/             build, run, export and check entry points
docs/                Current scope, contracts and decisions
```

Use [CONTRIBUTING.md](CONTRIBUTING.md) for build and authoring instructions. The [walkthrough](docs/gameplay-script.md), [architecture](docs/architecture.md) and [asset pipeline](docs/sprite-asset-pipeline.md) define this prototype. Coding agents follow [AGENTS.md](AGENTS.md).

The previous Apple project and its authored material remain in Git at the immutable checkpoint linked from [history](docs/history/README.md). They are not dependencies of the Linux prototype. This reset does not merge or close its existing GitHub work.

MIT for original contributions. Third-party dependencies and assets retain their own licences; see [contribution requirements](CONTRIBUTING.md#assets-and-licensing) and [historical provenance](docs/history/README.md#authored-material-and-provenance).
