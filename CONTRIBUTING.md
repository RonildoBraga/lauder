# Contributing to Lauder

People and AI-assisted contributors are welcome. The current Swift/RealityKit greybox is a single-hero outdoor/house prototype; the README's [current prototype](README.md#current-prototype) has the status.

## Before working

Read the [README](README.md) and the documents relevant to the change:

- [History index](docs/history/README.md) and preserved [story bible](docs/story/story-bible.md) only for assigned historical/narrative work; they do not define the current hero or mechanics.
- [Architecture](docs/architecture.md) and [prototype plan](docs/prototype-plan.md) for technical work.
- [Gameplay walkthrough](docs/gameplay-script.md) for the player experience, and the distinction between current behaviour and planned interactions.
- [AGENTS.md](AGENTS.md) when using a coding agent.

Distinguish agreed foundations from working proposals. For changes to the story foundations, engine, architecture or prototype scope, explain the proposal in an issue before investing in a large rewrite, unless an existing issue or maintainer assignment already describes that work.

An explicit maintainer assignment or instruction authorises that task. Avoid asking again for permission already supplied by that assignment. Implementation begins from an explicit assignment, not from the existence of a plan.

## Naming conventions

Keep each platform's and tool's files in its own top-level folder, as the [project structure](README.md#project-structure) shows: `apple/` for the app, `blender/` for saved level and animation sources/exporters, and `sprites/` for capture recipes/tools and generated image families. Later platforms can share the checked content and images. A later platform gets a folder of its own beside `apple/`. Use lowercase names for manually maintained folders, with hyphens between words when needed. Swift source filenames use PascalCase, such as `GameWorld.swift`. Other documentation and script filenames use lowercase kebab-case, such as `visual-direction.md` and `export.py`. Importable Python helper modules use snake_case to match Python imports.

Preserve conventional names: `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `LICENSE`, `Info.plist` and `Lauder.xcodeproj`. Leave Xcode/tool-owned internal folder names unchanged. Targets, modules and products remain `Lauder` and `LauderTests`. Asset resource names retain their intentional case.

## Pull requests

Use a branch or fork and open a small, focused pull request. Describe the problem, the resulting change and the validation performed. Keep related documents consistent and avoid unrelated cleanup.

Create extra Git worktrees under the repository's ignored `.local/worktrees/<name>/` directory.

Keep each implementation PR to one milestone, phase or assignment, or smaller.

Maintainers review and merge contributions. Be respectful and specific in feedback. AI-assisted work has the same expectations for correctness and provenance as any other contribution; the person submitting it remains responsible for reviewing it.

## Review channel

Reviewers and implementers exchange findings in GitHub issues and pull requests, as [AGENTS.md](AGENTS.md#review-channel) sets out.

## Validation

For documentation changes, check relative links and consistency with the story and technical plan. Explain any assumptions or checks you could not perform.

Select stable Xcode 27.2 and install an iOS 27 or later iPhone simulator runtime. With Git LFS assets downloaded, run the standard validation command from the repository root:

```sh
./scripts/check
```

The script first checks that the required Git LFS assets, the combat sounds and mannequin pose resource, exist and are downloaded payloads rather than Git LFS pointers. Missing assets produce `git lfs install` and `git lfs pull` recovery instructions before any Apple tools run; Git LFS itself is not required when the payloads are already present.

It checks shared scenario/resource declarations, checked level data, mannequin poses and all committed image families, including packaging, provenance and drift mutations. These portable checks require no Blender. It separately compiles the actor sampler from its recipe's source list; a successful app build does not cover that executable ([#325](https://github.com/RonildoBraga/lauder/issues/325)). It then runs offline release-contract tests without credentials and recording-lifecycle tests without Simulator, checks the retained Blender privacy helper, confirms that the [combat sounds](#sounds) and the [app icon](#app-icon) match their generators, validates the downloaded [sound library](sounds/README.md) against its manifest, runs the selected toolchain's `swift format` with the committed `apple/.swift-format`, builds the shared `Lauder` scheme and runs the hosted Swift Testing target. It also builds optimized Release and runs startup/resource-isolation tests for the normal native house renderer. It prefers an already booted eligible iPhone simulator, otherwise chooses an installed one deterministically. Successful runs remove their own temporary build products, logs and result bundle. Failed runs retain their generated output outside Git and print the directory path for inspection.

The [Check workflow](.github/workflows/check.yml) runs the same command for pull requests and pushes to `main`, with a manual trigger available. It selects Xcode 27.2 on GitHub's [`xcode-27` runner](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md), downloads LFS payloads and requires no signing credentials. A configured workflow is not a successful run; inspect its result for the current commit. Runner/toolchain failures fail the check and must be investigated rather than reported as a passing app test.

The script honours `DEVELOPER_DIR` for a side-by-side Xcode installation. `LAUDER_DESTINATION` can override the Xcode destination; `LAUDER_DEVELOPMENT_TEAM` supplies a signing team for a physical-device test. Configure your Apple account and signing locally in Xcode first; do not commit those values or device identifiers. The default simulator check does not need code signing.

Keep tests focused on meaningful behaviour. Simulator imports do not prove animation or controls on a physical phone; report the device, toolchain and actual observations separately.

Use Simulator for everyday scene, gameplay and interface iteration, with the keyboard controls of the [input contract](docs/prototype-plan.md#input-and-interaction-contract). The on-screen touch controls can also be exercised with a pointer, which does not establish physical multi-touch behaviour. Live PS5 stick input has not worked in the tested Simulator setup, even with Device Hub visible. Generic MFi enumeration does not prove controller forwarding, so use the keyboard for Simulator playtests.

Enable **Capture Keyboard** in Device Hub before playing. Tap Escape for Pause/Resume; holding Escape releases keyboard capture so you can use the Mac normally.

### Scripted Simulator playtests

`./apple/scripts/playtest` plays scripted scenarios in the rendered app, so an agent or contributor can check behaviour without driving the game by hand:

```bash
./apple/scripts/playtest
```

```bash
./apple/scripts/playtest outdoor-journey outdoor-defence outdoor-recovery outdoor-focus outdoor-sprint outdoor-lunge outdoor-shortcut
```

It builds the Debug app, launches it with `-LauderPlaytest <scenario>`, records the screen and reports pass/fail with reasons, frame/simulation times, health/stamina, actual contacts, blocks, evasions and Retry. Summaries also report actual camera projection, pitch, offset, optional orthographic vertical span and observed attack-warning kinds. It saves marked screenshots, video, traces and summaries under `.local/playtest/<time>/`, which Git ignores, or under `--output`.

Use `./apple/scripts/playtest --list` for the current scenario inventory. Coverage includes mission completion, optional upstairs/shortcut exploration, simultaneous pursuit, both stairs, defensive timing, Focus, sprint/lunge, wall contact, lifecycle and Retry. Scenarios live in `apple/sources/world/Playtest.swift`; keep exact completed results in the [prototype plan](docs/prototype-plan.md#verification-status), rather than maintaining another list here.

Scenario input passes through the ordinary controls and input rules. The HUD shows the route result; the runner records trace/summary evidence. The runner is compiled only in Debug and starts only when requested; released TestFlight builds contain no runner. `PlaytestTests` drives the same scenarios without rendering as part of `./scripts/check`. Headless success, rendered Simulator timing and pointer-driven touches do not establish physical controls, multi-touch, haptics or enjoyment.

The current camera is fixed orthographic at 35° pitch / 45° yaw. Debug retains bounded projection/pitch controls for comparison; Release ignores those overrides. Run `--help` for accepted values:

```sh
./apple/scripts/play --camera-projection perspective
./apple/scripts/play --camera-projection orthographic
./apple/scripts/playtest outdoor-defence outdoor-focus --camera-projection orthographic
```

Compare marked phases and their recorded timestamps, since screenshot capture is asynchronous. The dated [camera comparison](docs/history/prototype-plan-through-build-57.md#camera-pitch-comparison--verified-in-simulator) preserves measurements. The [walkthrough](docs/gameplay-script.md) and [current plan](docs/prototype-plan.md) own gameplay behaviour; [bridge history](docs/bridge-prototype-plan.md) retains earlier results.

If the Simulator keeps crashing in Apple's **PosterBoard** at startup, before Lauder launches, create a new Simulator device rather than looking for the cause in Lauder.

On the phone, controllers and touch share one input path, whose controls the [input contract](docs/prototype-plan.md#input-and-interaction-contract) lists. On source changes, cancel old touch captures and require neutral input. Pause keeps the touch surface mounted: even a finger resting at the stick centre must lift before the release gate clears. At an assigned phone checkpoint, check simultaneous stick/button touches, Pause with held fingers, cancellation and source changes on the physical phone. Earlier controller tests and single-pointer Simulator checks do not prove these behaviours on a new build.

Use Simulator for everyday checks and intermediate PRs; the [prototype plan](docs/prototype-plan.md) sets the phone checkpoints. Before declaring each milestone complete, use the baseline iPhone 13 Pro Max to verify its affected controls, movement/collision, camera, Pause/Resume, input release, interruptions and disconnect/reconnect. Measure frame pacing for performance claims. Xbox controllers share the input path but have not been tested on hardware. Simulator timing is not phone evidence. The foreground game stays awake, including Pause, and normal idle locking resumes on leaving it. Record results and remaining gaps in the milestone's pull request.

### Playable house lighting preview

```sh
./apple/scripts/play --house-lighting
./apple/scripts/house-lighting --views workshop upper cellar outside-east --controls lit no-sun no-candles no-blockers --output .local/house-light-controls
./apple/scripts/playtest outdoor-journey outdoor-pursuit outdoor-cutaway --house-lighting
```

These Debug commands keep the proven fixed camera and native house/mannequin renderers; they are mutually exclusive with sprite/style comparisons. The [linked rig guide](blender/lighting/house/README.md) owns authoring and deliberate baking. Do not edit the canonical house or current artist document to adjust the separate rig. Standard checks verify its receipt and mutation tests without Blender. Normal Release now opens native sunset/candle gameplay and ignores Debug defaults, following the maintainer’s [renderer decision](docs/decisions/0037-native-house-rendering.md). It does not define `DEBUG` or include comparison/capture/playtest runners or their textures/maps. Retained sprite comparisons stay available in Debug. Standard checks exercise Release startup and verify actual resource inclusion/exclusion. The [report](docs/reviews/playable-house-lighting.md) separates static controls, gameplay and physical results.

## World and animation authoring

The separate [room lighting comparison guide](blender/lighting/room-comparison/README.md) covers its saved source, explicit shell controls, offline indirect bake and Simulator capture command. It does not change the playable house or its editing workflow.

The canonical [asset pipeline](docs/sprite-asset-pipeline.md) defines sources, generated outputs, coordinates, capture settings, depth, budgets and validation. [ADR 0031](docs/decisions/0031-blender-level-authoring.md) defines the Blender house migration in [#329](https://github.com/RonildoBraga/lauder/issues/329); the [plan](docs/prototype-plan.md) records its implementation gates. Saved `blender/levels/house/house.blend` is the editable level authority, exported to `apple/sources/content/house-level.json`. Do not maintain a second editable layout in Swift or hand-edit generated JSON. Swift retains collision/navigation algorithms and gameplay/visibility policy.

For floor inspection and Outliner navigation, follow the single [house authoring guide](blender/levels/house/README.md#inspect-by-floor). Its Collections and floor View Layers change editor visibility only; preserve object parenting, stable IDs, transforms and render flags. Saved-preset/export parity is verified; the [plan](docs/prototype-plan.md#verification-status) tracks current app/capture/review gates separately from earlier source-bound gameplay evidence.

For structural edits, follow [Update the connected shell](blender/levels/house/README.md#update-the-connected-shell). Run the session-only `edit.py`, change a supported control, explicitly update, inspect and save before export. Keep generated structural pieces under their existing floor/cutaway owners. Footprint, storeys, exterior openings and stairs remain fixed references; the first migration exposes internal partition height and hall width. Neither export nor app startup repairs or saves stale geometry.

The same guide covers the [session lighting preview](blender/levels/house/README.md#lighting-preview). Saved SUNs and scene exposure drive the shared sunset profile; lighting edits require export and fresh affected sprite captures, as defined by the [pipeline](docs/sprite-asset-pipeline.md#shared-lighting). Changing native lights alone cannot update baked images.

Use the existing Blender executable (shown as `blender` below) to export the saved source in a separate headless process. Export and validate from the repository root:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/levels/house/export.py -- --publish
python3 -I -B blender/levels/house/verify.py
python3 -I -B blender/levels/house/test-level.py
```

`--publish` writes the canonical runtime JSON and provenance manifest without saving the `.blend`. A scratch export instead supplies `--source` and `--output` after `--`, with output under a fresh `.local/` directory. After authoring/exporter changes, run `python3 -I -B blender/levels/house/test-blender.py` and `python3 -I -B blender/levels/house/test-shell.py` for independent scratch-scene/exporter and shell checks; both need installed Blender. The guarded `build.py` is a one-time migration aid, not a command for regenerating or overwriting the authored source.

Preserve the open artist document and failed scratch output. Retain layout, visual identities/parents, section ownership and gameplay unless the assigned change explicitly alters them. Normal app checks consume checked JSON without requiring Blender; a runtime snapshot is for parity validation, not another authoring source. Geometry/appearance edits may also require new house images; the [pipeline](docs/sprite-asset-pipeline.md#house-images) defines that separate step.

### House image capture

After exporting the saved level, produce the exact runtime-resolved visual snapshot and bake it:

```sh
./apple/scripts/house-pilot --export-sprites --output .local/house-sprite-layout
python3 -I -B sprites/scripts/house-export.py --layout .local/house-sprite-layout/geometry.json --output .local/house-sprite-bake --publish
```

The snapshot command needs an iOS Simulator. It constructs the checked Blender-authored level using the same Swift Float32 transforms and generated cap geometry as normal play, then writes `geometry.json`. Swift resolves exported content; it does not supply another editable layout. The separate headless Blender bake consumes that snapshot and records level/source/producer provenance. This avoids maintaining another matrix/geometry resolver in Python. Use fresh output directories and run portable/native validation after publishing. Saved-level export itself is headless and does not need Simulator.

For body rigs and Actions, follow the [mannequin source instructions](blender/animations/mannequin/README.md). Rebuild/export intentionally, preserving source fingerprints; do not save or alter the open artist scene. [Sprite tools](sprites/README.md) lists actor capture and portable image validation commands. The retained `blender/scripts/privacy.py` strips local paths from deliberate generated sources; it is not a bridge editor.

### Rendering comparisons

```sh
./apple/scripts/play
./apple/scripts/play --sprite-pilot
./apple/scripts/playtest --sprite-pilot
./apple/scripts/play --sprite-pilot --house-textures
```

The first command is the 3D/live-lit Debug control. `--sprite-pilot` alone selects hero, sentry and modular house sprites; normal Release uses the native sunset/candle renderer. Adding `--house-textures` selects the retained hero/workshop comparison with 3D sentries, not the full scene candidate. These command meanings apply to the current integration, not retrospectively to the dated [#327 evidence](docs/reviews/scene-sprites.md). Both environment image paths are mutually exclusive. Missing or invalid selected resources block play rather than silently restoring another renderer.

### Sealed section comparison

```sh
./apple/scripts/house-pilot --scene-sprites --views outside-east outside-west outside-north outside-south --output .local/exterior-comparison
./apple/scripts/playtest outdoor-cutaway --sprite-pilot
```

Use fresh output directories. `house-pilot --help` lists house, doorway, tall-section and narrow-passage views, plus closed/base/uniform controls. Captures record real cut levels, interior eligibility, renderer bindings and ownership errors with a frozen rule clock. They are static comparisons, not traversal, fade or phone-performance evidence. Ordinary input-driven routes separately check cutaway/restoration throughout movement. Test fixtures retain their native opaque shapes.

The old [workshop pilot](docs/decisions/0027-workshop-texture-pilot.md) remains a Debug control. Its `house-pilot --export-layout` and `blender/environments/house-pilot/export.py` snapshot/bake commands operate on that bounded experiment, not the new saved level source. Keep its resources outside the new house atlas path and never load both environments together. The paused `apple/scripts/sprite-probe` similarly remains a finite calibration tool, not gameplay evidence.

Preserve `COMPRESS_PNG_FILES = NO` and `STRIP_PNG_TEXT = NO` in both configurations: either conversion changes encoded page bytes. Strict bundle hash/dimension checks cover copying, not actual GPU residency or phone frame pacing. Authoring files and intermediate frames never join app resources.

The approved [cleanup record](docs/legacy-cleanup-review.md) retires the bridge editor, registry and reference exports. Study the [historical checkpoint](docs/milestones/bridge-prototype.md) in a separate worktree with that revision's instructions/LFS objects; do not reinstall the retired extension into the current workflow.

## TestFlight builds

TestFlight builds use the app ID `com.ronildo.lauder` and the maintainer's paid team, which is passed at archive time with `DEVELOPMENT_TEAM` and kept out of the repository. Archive the Release configuration for `generic/platform=iOS` with automatic signing and `-allowProvisioningUpdates`, then upload with `xcodebuild -exportArchive` and an export-options file whose method is `app-store-connect` and destination `upload`. Each upload needs a build number not used before for its version. The committed `CURRENT_PROJECT_VERSION` selects the intended build; discover and choose an unused number before its review and upload. Internal testers receive each build automatically, and the pause menu shows which one they are playing, such as **Lauder 0.1.0 (14)**. Upload only with the maintainer's go-ahead.

An existing App Store Connect API upload key can authenticate both archive and export/upload. Pass `-authenticationKeyPath "$LAUDER_ASC_KEY_PATH"`, `-authenticationKeyID "$LAUDER_ASC_KEY_ID"`, `-authenticationKeyIssuerID "$LAUDER_ASC_ISSUER_ID"` and `-allowProvisioningUpdates`; these variables refer to private local values, never committed credentials. Identify the existing authorised key rather than choosing arbitrarily if several exist. API authentication does not depend on Xcode's saved Apple-account session or a connected phone; signing material must still match the selected team. Keep keys, JWTs and full signing logs private.

Discover Lauder's own App Store Connect record by bundle ID, and inspect both build records and accepted/processing build uploads before selecting and committing a number. Record the source commit and verify the signed archive's bundle ID, version/build, team and symbols. A previous archive is reusable only when its source is correct and its number remains unused. Upload for internal TestFlight testing using Lauder's distribution settings; preserve existing tester membership. Completion requires successful Apple processing and verified availability to the existing intended groups, not only a successful upload command. An explicit assignment may authorise a sequence of reviewed merges and TestFlight deliveries; do not request the same approval at every milestone or treat Simulator delivery as physical-playtest evidence. The [current prototype plan](docs/prototype-plan.md) defines active scope; [ADR 0031](docs/decisions/0031-blender-level-authoring.md) defines the assigned authoring migration.

### Reproducible release command

`apple/scripts/testflight` provides the same Lauder-only discovery, archive, upload and verification path to every maintainer or agent. Its Python dependency is release tooling only; it does not join the app or normal checks. Use a local virtual environment if needed:

```sh
python3 -m venv .local/release-tools
. .local/release-tools/bin/activate
python3 -m pip install -r apple/scripts/requirements-release.txt
```

Configure `LAUDER_DEVELOPMENT_TEAM`, `LAUDER_ASC_KEY_PATH` and `LAUDER_ASC_ISSUER_ID` privately before release commands. `LAUDER_ASC_KEY_ID` may be supplied explicitly; otherwise it is read from the selected `AuthKey_<KEY_ID>.p8` filename. An explicit ID must match that filename. The command selects no key arbitrarily, and `--help` plus offline tests need no credentials. Keep these environment values and keys out of Git and chat.

Choose a fresh delivery directory below `.local/`, then discover Lauder's own record and unused build numbers:

```sh
python3 apple/scripts/testflight discover --output .local/testflight/delivery
```

Commit the chosen build number, finish review and merge the intended source. Replace `REVIEWED_COMMIT_SHA` below with the completed-review commit. Archive requires clean `main` with that exact reviewed tree; it runs `./scripts/check` and binds a successful check receipt and log digest to the frozen source. It then creates a signed Release archive, verifies its bundle/version/build/team and matching dSYM, and records its fingerprint:

```sh
python3 apple/scripts/testflight archive --output .local/testflight/delivery --reviewed-commit REVIEWED_COMMIT_SHA
python3 apple/scripts/testflight upload --output .local/testflight/delivery
python3 apple/scripts/testflight wait --output .local/testflight/delivery --timeout 600
```

For an explicitly maintainer-authorised **internal TestFlight preview before merge**, commit
the discovered unused build number and finish review on a clean named non-main branch. Add
`--reviewed-preview` to the archive command only:

```sh
python3 apple/scripts/testflight archive --output .local/testflight/delivery --reviewed-commit REVIEWED_COMMIT_SHA --reviewed-preview
```

The exact reviewed tree is still required, and archive still runs the complete standard check.
The manifest and check receipt record the branch. Archive and upload require that same branch,
commit and tree throughout; changing to another branch at the same commit is refused. Upload
uses the recorded preview context without a command-line override. Discovery, upload, status
and wait reject `--reviewed-preview`; their other safeguards are unchanged. The normal archive
command still requires clean `main`. A preview is not permission to merge or evidence of phone
acceptance, and it still needs the maintainer's release go-ahead.

The command refreshes accepted/processing reservations before archive and upload. Upload rechecks the source, check receipt, archive fingerprint and fixed internal-only export settings. It records the attempt before invoking Xcode and uses exclusive operation locks. An attempted or interrupted upload is never replayed automatically: inspect `status` and private logs before deciding how to recover. Do not remove an attempt receipt merely to retry.

`status` makes one read-only check; `wait` polls for at most the requested interval. Both return **0 only when the existing internal testers can access the processed, unexpired Lauder build**, **2 while pending or after a wait timeout**, and **1 on an error**. Verification requires unchanged existing group/tester membership. These commands do not invite testers, change group membership, alter distribution settings or submit an App Store review. Upload-command success alone is not completion.

Private records, full Xcode logs, archives and symbols stay in the selected directory with restricted permissions. The directory has an ownership receipt; source paths, symlinked output directories and nonempty unrelated directories are refused. A status error is saved separately so an earlier successful processing proof is preserved. Run the offline release-contract tests without keys or network:

```sh
python3 -I -B apple/scripts/test-testflight-release.py
```

## Git LFS and cloning

Install [Git LFS](https://docs.github.com/en/repositories/working-with-files/managing-large-files/installing-git-large-file-storage) before cloning assets:

```sh
git lfs install
git clone https://github.com/RonildoBraga/lauder.git
cd lauder
git lfs pull
```

For an existing clone, run `git lfs install` and then `git lfs pull` from the repository. Without LFS, an asset may be only a small pointer file. Inspect `git lfs ls-files` and confirm the needed assets are present before opening them.

The repository's [`.gitattributes`](.gitattributes) tracks selected editable and delivery formats with LFS while Swift, JSON, Markdown and text USD (`.usda`) stay in ordinary Git.

For PNG/JPEG and other binary image or texture formats without a format-wide LFS rule, files larger than **1 MiB (1,048,576 bytes)** require an explicit-path LFS rule before committing. PNG/JPEG files at or below that size stay in ordinary Git. This threshold is repository policy, not a GitHub file-size limit; existing format-wide LFS rules still apply regardless of size. Measure the file's byte count, for example with `wc -c < path/to/texture.png`.

Inspect mixed-format `.usd` files separately: binary `.usd` requires an explicit-path LFS rule regardless of size; text `.usd` stays in ordinary Git. Confirm a new asset's filter with `git check-attr filter -- path/to/asset` before committing it. See [GitHub's LFS configuration guidance](https://docs.github.com/en/repositories/working-with-files/managing-large-files/configuring-git-large-file-storage).

### Usage and cost

LFS storage and bandwidth draw from the repository owner's account-wide allowance. New binary revisions consume storage, and public downloads consume bandwidth. Keep private account usage and billing details out of public issues and commits. Use [GitHub's current included-usage reference](https://docs.github.com/en/billing/reference/product-usage-included) and [LFS billing guidance](https://docs.github.com/en/billing/concepts/product-billing/git-lfs), rather than assuming a public repository has unlimited asset storage.

If allowance is exhausted or uploads are blocked, stop the asset upload and report it. Do not bypass LFS by committing the binary to ordinary Git, buy storage, or change billing budgets without the maintainer's explicit authorisation.

## Assets and attribution

Original contributions are submitted under the project's [MIT licence](LICENSE). Clearly identify third-party material and its applicable terms; maintainers must be able to verify that it can be included.

Submit original material or material you are entitled to contribute. For third-party art, audio, fonts or models, include the source, licence and required attribution. Do not assume that a downloadable or AI-generated asset is automatically suitable for redistribution.

Group each asset's editable source, deliberate delivery export and a short provenance note together in the repository; use LFS for the applicable binaries. The note records the creator/source URL, licence and attribution, file sizes, and how the export was produced. The active [mannequin authoring folder](blender/animations/mannequin/README.md) keeps its saved sources, scripts, provenance manifest and review outputs together; the checked pose JSON is its runtime delivery. Keep generated build products and caches out of source control.

The active pipeline uses saved Blender level/pose sources, generated runtime JSON and shared hero/sentry/house image families. The [pipeline](docs/sprite-asset-pipeline.md) owns their canonical paths and provenance. The bridge editor and reference assets remain historical checkpoint material under the [approved cleanup](docs/legacy-cleanup-review.md); [ADR 0031](docs/decisions/0031-blender-level-authoring.md) replaces the disposable Swift-authored house without restoring old tooling.

### Sounds

The three active combat sounds in `apple/sources/content/sounds` are original: [`apple/scripts/make-sounds.py`](apple/scripts/make-sounds.py) generates `sword-swing`, `strike-body` and `strike-block` with Python's standard library, under the project's MIT licence. They reuse the bridge prototype's deterministic samples unchanged as placeholder swing/body/block feedback. They are 16-bit mono WAV files at 44.1 kHz, stored with Git LFS. The thirteen retired weapon/robot WAVs are available only at the historical checkpoint in [blender/reference-exports/sounds](https://github.com/RonildoBraga/lauder/tree/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/reference-exports/sounds) and are not packaged. After changing the script, run it from the repository root and commit the files it writes:

```sh
python3 apple/scripts/make-sounds.py
```

`./scripts/check` fails while the committed files differ from what the script makes. A recording can later replace a sound under the same name, with no change to the game's code: record its source, licence and attribution here, and change the script so that it no longer makes or checks that sound.

Downloaded sounds chosen for the game go in the [sound library](sounds/README.md). It records each file's source, licence and hashes, and `./scripts/check` validates every file against that record. None of these sounds is packaged yet.

### App icon

The placeholder app icon, `apple/sources/app/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, is drawn by [`apple/scripts/make-app-icon.py`](apple/scripts/make-app-icon.py) with Python's standard library: the single hero in simple shapes, with a raised sword and a shield, standing on a warm ring, in the mannequin's colours. It stands in until icon art is assigned. To reproduce it:

```sh
python3 apple/scripts/make-app-icon.py
```

`./scripts/check` fails while the committed icon differs from what the script draws, beyond a step in a colour channel that another platform's maths could account for.

### Target membership

`apple/sources/` and `apple/tests/` are Xcode folder-synchronised groups. The app target also synchronises `sprites/atlas/`; Xcode flattens those generated hero, sentry and house resources into the bundle root, so every basename must be globally unique. Runtime level/pose JSON and sound/control resources stay under `apple/sources/content/`. The [pipeline](docs/sprite-asset-pipeline.md#packaging-and-validation) describes exact preflight, resource-contract and built-bundle coverage. Add new runtime outputs to those checks rather than copying authoring sources, recipes, notes or scratch renders into the target.

`apple/sources/app/Info.plist` is a typed build input, not a copied resource. No `.blend` authoring file is packaged. Review membership when adding any non-runtime file under a synchronised directory. Keep signing credentials, API keys, device identifiers, local account details, generated builds and caches out of the repository.
