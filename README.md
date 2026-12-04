# Lauder

An open-source Apple game prototype combining deliberate sword combat, exploration and a nostalgic isometric presentation.

## Current prototype

One hero explores a courtyard and a single-floor house. Recover the rear-room package and return to the street exit while two sentries pursue through open doorways. Optional hall medicine and a rear-door control create a recovery/shortcut detour. There is no cellar, upper floor or stair in the playable map. Movement, sprint, Guard, Dodge, Focus, stamina and combat remain governed by shared rules; the [walkthrough](docs/gameplay-script.md) describes the route.

Hero, sentries and house use baked sprites on capture-matched depth surfaces. Blender owns geometry, lighting and animation sources; Swift/RealityKit retains gameplay, elevation, collision, navigation and selective cutaways. The fixed orthographic camera uses 35° pitch / 45° yaw. Bake sunset outside and candlelight inside; actor tint is approximate colour modulation. Ordinary terrain and gameplay cues retain simple 3D presentation. [ADR 0038](docs/decisions/0038-sprite-only-presentation.md) retires the native-house renderer and permanent comparison modes.

The house-authoring correction in [#362](https://github.com/RonildoBraga/lauder/issues/362) is in progress: one connected exterior-wall mesh with real door/window holes replaces the former control-generated wall assembly. Floors, roof and internal partitions remain separate. Export pieces are generated delivery data, with no manual assembly or independent editing; [ADR 0040](docs/decisions/0040-connected-exterior-wall-mesh.md) records that boundary. This change has not been delivered to the phone.

Latest delivered internal TestFlight build: **0.1.0 (61)**, using the sprite presentation. Apple processing and existing tester access are verified in the [delivery report](docs/reviews/sprite-stabilization-testflight.md); installation and physical acceptance remain separate. This delivered build predates the one-floor revision in [#360](https://github.com/RonildoBraga/lauder/issues/360). The [prototype plan](docs/prototype-plan.md) owns checks and outstanding gates. The earlier [sprite phone check](docs/reviews/sprite-phone-validation.md) measures a different source's short smooth route; production actor shadows and sustained efficiency remain unresolved.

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
