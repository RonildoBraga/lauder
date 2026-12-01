# Lauder

An open-source Apple game prototype combining deliberate sword combat, exploration and a nostalgic fixed-camera presentation.

## Current prototype

Explore one outdoor site and a house with ground, upper and cellar levels. Recover the cellar package and return to the street exit while two persistent sentries pursue through doors and stairs. One hero uses a sword, Guard, Dodge, Focus, sprint and stamina. The [walkthrough](docs/gameplay-script.md) explains the route; the [prototype plan](docs/prototype-plan.md) owns current scope, review and delivery status.

**Delivered control:** TestFlight 0.1.0 (59), source `b6afe34`, with [verified processing and existing-tester access](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225). The scene-sprite extension in [PR #328](https://github.com/RonildoBraga/lauder/pull/328) remains an unmerged candidate. [PR #331](https://github.com/RonildoBraga/lauder/pull/331), tracked in [#329](https://github.com/RonildoBraga/lauder/issues/329), makes Blender the level source and adds saved floor-browsing presets while preserving the existing game. The [plan](docs/prototype-plan.md#verification-status) owns current verification and review gates; the [follow-up report](docs/reviews/blender-floor-collections.md) records source-bound evidence.

The current [#335 task](https://github.com/RonildoBraga/lauder/issues/335) aligns the cellar, ground and upper exterior walls on the same 20 × 9 metre interior footprint and tests a separate one-room candle-lighting diagnostic. Normal gameplay retains its baked rendering controls. The diagnostic uses neutral idle sprites and a native 3D room; it is not an adopted room-lighting system. The [physical iPhone follow-up](docs/reviews/candle-lighting-phone.md) passes basic indoor sun exclusion and candle response, while ineffective exterior/upper positive controls leave broader isolation inconclusive. The maintainer did not accept the appearance and requested an approach review; gameplay and sustained phone performance remain unverified for this lighting path. The [plan](docs/prototype-plan.md#next-gate) owns that review; the [original experiment](docs/reviews/candle-lighting-pilot.md) retains Simulator failures and limited native-Mac observations. Earlier [sunset evidence](docs/reviews/sunset-lighting.md) remains attributed to its original source. The authorised [#337 comparison](https://github.com/RonildoBraga/lauder/issues/337) adds a separate saved room with indirect lighting, shadowed spots, matched sprite/3D controls and a simpler shell-authoring proof; see its [report](docs/reviews/room-lighting-comparison.md). The [physical phone follow-up](docs/reviews/room-lighting-phone.md) verifies the darker result after disabling RealityKit's default image light; signed cable preview 59.339 is installed for review. Production adoption and camera-cutaway changes remain review gates.

Swift/RealityKit retains movement, collision, elevation, navigation and visibility. The Blender level and saved animation sources supply authored content; generated data and fixed-camera images supply the candidate app's content. The camera stays orthographic at 35° pitch / 45° yaw. See the [architecture](docs/architecture.md) and canonical [asset pipeline](docs/sprite-asset-pipeline.md) for ownership and rendering limits.

## Play and contribute

Use Xcode 27.2 and an iOS 27 or later iPhone Simulator. Follow [CONTRIBUTING.md](CONTRIBUTING.md) for setup, checks, authoring commands and releases.

```sh
./scripts/check
./apple/scripts/play
./apple/scripts/play --sprite-pilot
./apple/scripts/playtest --sprite-pilot
```

Debug retains a 3D control; `--sprite-pilot` selects the scene-sprite candidate. Release on the candidate branch prepares its image families by default. That does not update a delivered TestFlight build. Use WASD, F Attack, Q Guard, Space Dodge, Tab Focus, Shift Sprint and Escape Pause in Simulator; the complete controller/touch mapping is in the [input contract](docs/prototype-plan.md#input-and-interaction-contract). Simulator controller enumeration does not prove live input forwarding.

## Project structure

```text
apple/
  sources/
    app/                 App entry and stable world lifetime
    gameplay/            Level loading, session, navigation and combat rules
    interface/           Shared input, touch capture and HUD
    world/               Camera, collision and scene/image presentation
    content/             Generated level/pose JSON, sounds and retained controls
  tests/                 Swift Testing
  scripts/               Checks, Simulator and release tools
blender/
  levels/house/          Saved house source and level exporter
  lighting/              Profile validation and session preview
  animations/mannequin/  Saved body rig, Actions and pose export
  environments/          Retained workshop comparison tooling
sprites/
  scripts/               Shared capture, packing and validation tools
  atlas/                 Generated images/manifests packaged once
    enemies/sentry/      Shared sentry appearance
    environment/house/   Independently visible house parts
    pilots/candle/      Bounded neutral idle-lighting diagnostic
  environment/           House capture recipe
docs/                    Architecture, current plan, decisions and evidence
scripts/check            Standard verification command
```

The implemented level-authoring migration is tracked in #329; its remaining validation/review gates are in the plan. Keep one app/module and one hosted test target. Authoring sources and scratch output never join app resources.

## Project documents

- [Architecture](docs/architecture.md): software responsibilities and interactions.
- [Asset pipeline](docs/sprite-asset-pipeline.md): level/animation/image sources, generated outputs and validation.
- [Prototype plan](docs/prototype-plan.md): scope, input contract, current status and next gates.
- [Decisions](docs/decisions/README.md): accepted choices and scoped supersessions.
- [Touch controls](docs/touch-controls.md): finger capture and lifecycle behaviour.
- [History](docs/history/README.md): retired bridge/squad story, checkpoints and original release evidence.
- [AGENTS.md](AGENTS.md): agent workflow and GitHub cross-review.

## Licence

MIT for original project contributions. Preserve contributed assets' provenance and separate terms; [historical art](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/README.md) and [Blender provenance](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/assets/README.md) remain at the immutable checkpoint.
