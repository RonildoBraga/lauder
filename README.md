# Lauder

A small Linux game prototype in C++20 and raylib, with a fixed isometric camera and Blender-authored 3D geometry presented through baked sprites.

## Current prototype

The prototype contains one room, a doorway, a hero and a pursuing enemy. Blender owns editable geometry and poses; the runtime owns input, collision, pursuit and simulation. [ADR 0039](docs/decisions/0039-linux-prototype.md) records the decision.

The room, sprite renderer, movement/combat rules and package-return loop are implemented. The Linux build, direct-export checks, rendered mission replay and automated keyboard-path checks pass. The maintainer also confirmed basic local operation on 10 December 2026. The [prototype plan](docs/prototype-plan.md) records the evidence and remaining play/hardware evaluation.

```sh
./scripts/run
./scripts/check
```

Move with WASD/arrows, attack with F, hold Q to guard, dodge with Space, pause with Escape and retry with R. M toggles sound, F1 shows collision/navigation, and X quits from Pause or an outcome screen. Gamepad bindings exist but have not been tested with physical hardware.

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

The previous Apple project and its authored material remain in Git at the immutable checkpoint linked from [history](docs/history/README.md).

MIT for original contributions. Dependencies retain their own licences in [THIRD_PARTY.md](THIRD_PARTY.md); see [contribution requirements](CONTRIBUTING.md#assets-and-licensing) and [historical provenance](docs/history/README.md#authored-material-and-provenance).
