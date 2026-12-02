# Lauder

An open-source Apple game prototype combining deliberate sword combat, exploration and a nostalgic isometric presentation.

## Current prototype

One hero explores an outdoor site and a house with aligned cellar, ground and upper floors. Recover the cellar package and return to the street exit while two sentries pursue through doors and stairs. An optional upstairs medical reserve creates a recovery detour. Movement, sprint, Guard, Dodge, Focus, stamina and combat remain governed by shared rules; the [walkthrough](docs/gameplay-script.md) describes the route.

Hero, sentries and house use baked sprites on capture-matched depth surfaces. Blender owns geometry, lighting and animation sources; Swift/RealityKit retains gameplay, elevation, collision, navigation and selective cutaways. The fixed orthographic camera uses 35° pitch / 45° yaw. Bake sunset outside and candlelight inside; actor tint is approximate colour modulation. Ordinary terrain and gameplay cues retain simple 3D presentation. [ADR 0038](docs/decisions/0038-sprite-only-presentation.md) retires the native-house renderer and permanent comparison modes.

The [prototype plan](docs/prototype-plan.md) owns actual checks, outstanding gates and delivery status. The latest delivered TestFlight build remains **0.1.0 (60)** with the earlier native presentation; this source migration is not a new upload. The preceding house stack and its status follow-up merged as [#351](https://github.com/RonildoBraga/lauder/pull/351) and [#352](https://github.com/RonildoBraga/lauder/pull/352). The maintainer cancelled build 61 before archive/upload: “No need to build 61” (project chat, 2 December 2026). [Delivery evidence](docs/reviews/house-shell-testflight.md) remains attributed to its original source. A separate [sprite phone check](docs/reviews/sprite-phone-validation.md) measures a short smooth route; production actor shadows and sustained efficiency remain unresolved.

## Play and contribute

Use Xcode 27.2 and an iOS 27 or later iPhone Simulator. Follow [CONTRIBUTING.md](CONTRIBUTING.md) for setup, authoring, validation and releases.

```sh
./scripts/check
./apple/scripts/play
./apple/scripts/playtest --list
```

Keyboard: WASD move, F Attack, Q Guard, Space Dodge, Tab Focus, Shift Sprint, E confirm and Escape Pause. Phone controls support PS5/Xbox extended controllers and touch; see the [input contract](docs/prototype-plan.md#input-and-interaction-contract). Simulator controller enumeration does not prove live stick delivery.

## Project structure

```text
apple/
  sources/
    app/          Stable world lifetime and activity
    gameplay/     Level loading, navigation, combat and mission rules
    interface/    Shared input, touch capture and HUD
    world/        Camera, depth, sprites, visibility and feedback
    content/      Generated level/pose/light-field data and current sounds
  tests/          Swift Testing
  scripts/        Validation, Simulator, capture and release tools
blender/          Saved house/lighting/rig sources and exporters
sprites/          Shared capture/packing tools, recipes and canonical atlases
sounds/           Validated CC0/CC BY candidates; not yet packaged
docs/             Current contracts, decisions and source-bound evidence
scripts/check     Standard verification command
```

Keep one app/module and one hosted test target. Authoring sources and scratch output never join app resources.

## Documents and licence

[Architecture](docs/architecture.md), [asset pipeline](docs/sprite-asset-pipeline.md), [prototype plan](docs/prototype-plan.md), [decisions](docs/decisions/README.md) and [touch controls](docs/touch-controls.md) own current behaviour and workflow. [History](docs/history/README.md) separates retired experiments from current requirements. Coding agents follow [AGENTS.md](AGENTS.md).

MIT for original contributions. Preserve contributed assets' provenance and separate terms; the [sound library](sounds/README.md) and immutable [historical asset record](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/README.md) retain attribution.
