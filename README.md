# Lauder

An open-source Apple game exploring deliberate close combat and exploration in a small 3D world, with a nostalgic fixed-camera presentation.

## Current prototype

Control one anonymous hero with a sword, shield, Dodge, Focus and stamina. Explore around one house, enter its ground floor, upstairs and cellar, recover the cellar package and return outside. Two persistent sentries can pursue through doors and stairs; careless movement can bring both into a fight. An optional service-door shortcut survives death Retry. This is a gameplay experiment, not a finished campaign or an open-world engine.

The camera is orthographic at 35° downward pitch and 45° yaw. The hero and baked sword/shield use pre-rendered pictures on capture-matched depth geometry. Enemies and the environment remain 3D. The workshop preview applies Blender-baked textures to existing 3D surfaces; collision, stairs, cutaways and combat retain their original owners. See the [architecture](docs/architecture.md) and [sprite pipeline](docs/sprite-asset-pipeline.md) for the boundaries and limitations.

**Available earlier control: 0.1.0 (57), source `1eb930e`, [PR #309](https://github.com/RonildoBraga/lauder/pull/309).** It is installed and launched on the baseline iPhone; the maintainer reports “it worked”. Apple processing and existing internal-tester access are verified. Exact notes and final release-integrity evidence are recorded on that PR. This integration combines the preview, its [parent #308](https://github.com/RonildoBraga/lauder/pull/308), the cleanup and the [build 56 delivery record](docs/reviews/sprite-depth-testflight-56.md), preserving their original source branches and signed archives. It publishes no new binary. Positive playtest feedback does not establish measured phone performance or resolve every visual gate.

The [prototype plan](docs/prototype-plan.md) holds current scope, verification and next gates. [Issue #310](https://github.com/RonildoBraga/lauder/issues/310) tracks removal of misleading old-project references. The retired bridge/squad/shooting game is preserved as [history](docs/history/README.md); its story and combat designs are not current implementation instructions.

**Integrated colour correction ([#304](https://github.com/RonildoBraga/lauder/issues/304), [PR #313](https://github.com/RonildoBraga/lauder/pull/313)).** The shared hero/workshop +0.63-stop correction and reviewed single-hero icon were integrated through [PR #320](https://github.com/RonildoBraga/lauder/pull/320). #313 is closed as integrated, not independently merged, and #304 is closed with the adopted scope recorded. The [colour report](docs/reviews/sprite-colour-calibration.md) and original PR retain their source-bound bake, review and delivery evidence. Integration publishes no new binary; build 57 remains the earlier control.

**Accepted cutaway direction ([#318](https://github.com/RonildoBraga/lauder/issues/318), [PR #320](https://github.com/RonildoBraga/lauder/pull/320)).** Sealed exterior sections reveal outdoor footing and actors while rooms remain concealed. Simulation-owned doorway membership prevents threshold/jamb flicker and concealed contact blockades. The maintainer tested cable preview 0.1.0 (58.4), source `cacee35`, and reports “it worked”; subsequent contact-edge corrections and merge verification are recorded on the PR. Tall/passage fixtures remain Debug comparisons. Phone acceptance is distinct from sustained performance or a new TestFlight delivery.

## Play and contribute

Use Xcode 27.2 with an iOS 27 or later iPhone Simulator. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup, capture, asset regeneration and TestFlight procedures.

```sh
./scripts/check
./apple/scripts/play
./apple/scripts/play --sprite-pilot --house-textures
./apple/scripts/playtest --sprite-pilot --house-textures
```

Debug keeps the 3D control unless the comparison flags are supplied; the Release phone preview loads the sprite hero and baked workshop by default. Simulator keyboard/pointer iteration is the everyday testing path. Live controller forwarding has not worked in the tested Simulator setup; enumeration alone is not input evidence.

| Action | Keyboard | PS5 / Xbox | Touch |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Movement stick |
| Attack | F | R1 / RB | Attack |
| Sprint | Hold Shift | Toggle L3 / left stick click | Run / Walk toggle |
| Guard | Hold Q | Hold L1 / LB | Hold Guard |
| Dodge | Space | Circle / B | Dodge |
| Focus / unfocus | Tab | R3 / right stick click | Focus / Unfocus |
| Pause / resume | Escape | Options / Menu | Pause / Resume |
| Menu confirm / Retry | E | Cross / A | Dedicated button |

See the [input contract](docs/prototype-plan.md#input-and-interaction-contract) for priority, neutral-release and lifecycle behaviour. Focus lets the hero retreat while facing an opponent; sprint temporarily faces travel. Accepted attacks and dodges commit their direction. Touch and controller comfort, sustained device performance and enjoyment need actual phone evidence.

## Project structure

```text
apple/
  sources/
    app/                 App entry and stable world lifetime
    gameplay/            Session, layout, navigation and value-only combat rules
    interface/           Shared input, touch capture and SwiftUI HUD
    world/               Collision, camera, presentation and Debug scenarios
    content/             Checked mannequin poses and generated combat sounds
      environment/       Canonical workshop texture and manifest
  tests/                 Combat, input, lifecycle, projection and collision tests
  scripts/               Simulator, verification and TestFlight tools
blender/
  animations/mannequin/  Saved body rig, Actions, provenance and pose export
  environments/          Workshop presentation bake and validation
  scripts/               Shared authoring privacy helper
sprites/                 Capture recipe, sampler, baker and offline validators
  atlas/                 Canonical hero atlas pages and manifest, packaged by the app
sounds/                  Downloaded CC0/CC BY sound library, manifest and validator, not yet packaged
docs/                    Current contracts, research, decisions and review evidence
  history/               Entry point to preserved project and delivery history
scripts/check            Shared full verification command
```

Keep one app/module and one hosted Swift Testing target. Shared input produces intents; fixed-step rules own outcomes; presentation consumes resolved state. No custom ECS or generic combat framework is needed. Editable asset sources stay outside the app resource tree; generated runtime outputs have one canonical location.

## Project documents

- [Gameplay walkthrough](docs/gameplay-script.md): the current house route and player choices.
- [Architecture](docs/architecture.md), [decisions](docs/decisions/README.md) and [prototype plan](docs/prototype-plan.md): current boundaries, constraints and verification.
- [Sprite pipeline](docs/sprite-asset-pipeline.md), [capture tools](sprites/README.md) and [visual direction](docs/visual-direction.md): current presentation and asset ownership.
- [Touch controls](docs/touch-controls.md): capture, source selection and interruptions.
- [Eitr research](docs/research/eitr-gameplay-and-reset-proposal.md): dated evidence, limitations and proposals.
- [History](docs/history/README.md): retired story/combat designs, checkpoints and source-bound release records.
- [AGENTS.md](AGENTS.md): contributor and cross-review workflow.

## Licence

MIT for the project. Preserve the separate provenance and licences of contributed assets, including when recovering historical files; see [historical art](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/README.md) and [Blender provenance](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/assets/README.md).
