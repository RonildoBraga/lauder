# Lauder

An open-source Apple game prototype combining deliberate sword combat, exploration and a nostalgic fixed-camera presentation.

## Current prototype

Explore one outdoor site and a house with ground, upper and cellar levels. Recover the cellar package and return to the street exit while two persistent sentries pursue through doors and stairs. One hero uses a sword, Guard, Dodge, Focus, sprint and stamina. The [walkthrough](docs/gameplay-script.md) explains the route; the [prototype plan](docs/prototype-plan.md) owns current scope, review and delivery status.

**Delivered internal preview:** TestFlight **0.1.0 (60)**, source `4444ec0`, opens the full house with sunset outside and candlelight indoors. Apple processing and existing internal-tester access are verified; [PR #342](https://github.com/RonildoBraga/lauder/pull/342) and the [delivery report](docs/reviews/house-shell-testflight.md) record the exact source and validation. The maintainer reports that this build worked; this is not a sustained performance measurement. Its source stack, with the review fixes, the doorway regressions and the upstairs medicine, merged into main as [#351](https://github.com/RonildoBraga/lauder/pull/351) (`fe92800`). Normal Release builds now open this renderer ([ADR 0037](docs/decisions/0037-native-house-rendering.md)). Main's later changes are not in a TestFlight build yet; the maintainer approved uploading main as 0.1.0 (61), and its delivery is recorded once Apple processing and tester access are verified. The maintainer has since chosen to return to the baked-sprite hybrid ([#355](https://github.com/RonildoBraga/lauder/issues/355)); that change is not implemented yet, so main and build 61 render natively.

**Earlier control:** TestFlight 0.1.0 (59), source `b6afe34`, retains its [processing/access evidence](https://github.com/RonildoBraga/lauder/pull/326#issuecomment-7292934225). The scene-sprite extension from [PR #328](https://github.com/RonildoBraga/lauder/pull/328) is merged as a Debug comparison. [PR #331](https://github.com/RonildoBraga/lauder/pull/331), tracked in [#329](https://github.com/RonildoBraga/lauder/issues/329), makes Blender the level source and adds saved floor-browsing presets. The [plan](docs/prototype-plan.md#verification-status) owns current review gates; the [follow-up report](docs/reviews/blender-floor-collections.md) retains source-bound evidence.

The [#339 task](https://github.com/RonildoBraga/lauder/issues/339) extended the accepted dark room lighting to a playable full-house phone preview: sunset outside, candles on each indoor floor, native 3D surfaces and the existing animated mannequin rigs. It retains the sprite comparisons, gameplay and current cutaway/interior-concealment rules. The [plan](docs/prototype-plan.md#verification-status) and [full-house report](docs/reviews/playable-house-lighting.md) own current checks and delivery status.

The assigned [#337 shell migration](https://github.com/RonildoBraga/lauder/issues/337) simplifies full-house construction in Blender: shared footprint/stair references and an explicit update generate the connected walls, slabs and roof while retaining separate cutaway owners. The [authoring guide](blender/levels/house/README.md#update-the-connected-shell) defines the supported controls; the [migration report](docs/reviews/house-shell-authoring.md) records parity and review gates. Its generated house is included in TestFlight 60.

The assigned [upstairs recovery detour #343](https://github.com/RonildoBraga/lauder/issues/343) separates optional upstairs medicine from the cellar package, giving an injured player a route choice. It preserves the house shell, two guards and free traversal. The [plan](docs/prototype-plan.md#verification-status) tracks its validation and review; it is not included in TestFlight 60.

The [aligned-house/candle diagnostic](docs/reviews/candle-lighting-phone.md) and [corrected static room phone comparison](docs/reviews/room-lighting-phone.md) preserve earlier results and their limitations. The latter identified RealityView's default image light as the cause of the bright result; the maintainer accepted the corrected darker appearance. The full-house preview is a separate assigned step, with native Release adoption now selected in [ADR 0037](docs/decisions/0037-native-house-rendering.md) and implementation review still open.

Swift/RealityKit retains movement, collision, elevation, navigation and visibility. The Blender level and saved animation sources supply authored content; generated data and fixed-camera images supply the candidate app's content. The camera stays orthographic at 35° pitch / 45° yaw. See the [architecture](docs/architecture.md) and canonical [asset pipeline](docs/sprite-asset-pipeline.md) for ownership and rendering limits.

## Play and contribute

Use Xcode 27.2 and an iOS 27 or later iPhone Simulator. Follow [CONTRIBUTING.md](CONTRIBUTING.md) for setup, checks, authoring commands and releases.

```sh
./scripts/check
./apple/scripts/play
./apple/scripts/play --sprite-pilot
./apple/scripts/play --house-lighting
./apple/scripts/playtest --sprite-pilot
```

Debug retains a 3D control; `--sprite-pilot` selects the scene-sprite candidate. The maintainer selected the native sunset/candle house for normal Release builds ([ADR 0037](docs/decisions/0037-native-house-rendering.md)). Debug comparisons remain available, while their textures/maps and capture controls stay out of Release. This source decision alone does not update the delivered TestFlight build. Use WASD, F Attack, Q Guard, Space Dodge, Tab Focus, Shift Sprint and Escape Pause in Simulator; the complete controller/touch mapping is in the [input contract](docs/prototype-plan.md#input-and-interaction-contract). Simulator controller enumeration does not prove live input forwarding.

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
  levels/house/          Saved house, shell controls and level exporter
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
sounds/                  Downloaded CC0/CC BY sound library, manifest and validator, not yet packaged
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
