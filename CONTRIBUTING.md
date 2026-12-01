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

Keep each platform's and tool's files in its own top-level folder, as the [project structure](README.md#project-structure) shows: `apple/` for the iPhone app, `blender/` for the rig and Actions, and `sprites/` for the capture recipe/tools and the generated hero atlas in `sprites/atlas/`, which later platforms can share. A later platform gets a folder of its own beside `apple/`. Use lowercase names for manually maintained folders, with hyphens between words when needed. Swift source filenames use PascalCase, such as `GameWorld.swift`. Other documentation and script filenames use lowercase kebab-case, such as `visual-direction.md` and `export.py`. Importable Python helper modules use snake_case to match Python imports.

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

It checks that scenario, active resource and sound declarations shared by Swift and Python agree, with mutation tests that detect drift. It verifies the simple body rig and mannequin export fingerprints without requiring Blender. It validates the committed sprite atlas and its provenance, and compiles the sprite export's pose sampler from the recipe's source list, which the app build does not cover. It then runs offline release-contract tests without credentials and recording-lifecycle tests without Simulator, checks the retained Blender privacy helper, confirms that the [combat sounds](#sounds) and the [app icon](#app-icon) match their generators, validates the downloaded [sound library](sounds/README.md) against its manifest, runs the selected toolchain's `swift format` with the committed `apple/.swift-format`, builds the shared `Lauder` scheme and runs the hosted Swift Testing target. It prefers an already booted eligible iPhone simulator, otherwise chooses an installed one deterministically. Successful runs remove their own temporary build products, logs and result bundle. Failed runs retain their generated output outside Git and print the directory path for inspection.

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

Use `./apple/scripts/playtest --list` for the current scenario names. The scenario families cover:

- The direct cellar-package mission: native fights, real injury/healing, continuous stairs, inside-latch return and the real exit, without an upstairs requirement.
- The optional upstairs control, real combat death and native Retry, then the retained rear entrance reaching supplies/exit without mandatory kills or consumed medicine.
- Faster sprint travel, actual stamina expenditure, exhaustion and release/recovery.
- A committed thrust, perpendicular sidestep and manually requested recovery counter.
- First-room directional blocking and timed dodge contact; native stage/world tests verify warning phase disappearance and interruption/reset cleanup.
- Pause/release/resume, fresh movement and native Restart.
- Active-enemy focus, backpedal/strafe, focus reset and exploration continuing after the first kill.
- Sustained stick pressure against the east exterior, including camera-forward movement, release/repeat and walk/run reversals, with full wall/roof opacity checked on every recorded frame (`outdoor-wall-contact`).

Scenarios are defined in `apple/sources/world/Playtest.swift`. With no scenario names, the script runs the current complete set. Keep names and exact completed results in the [prototype plan](docs/prototype-plan.md#verification-status), rather than maintaining a second scenario list here.

Scenario input passes through the ordinary controls and input rules. The HUD shows the route result; the runner records trace/summary evidence. The runner is compiled only in Debug and starts only when requested; released TestFlight builds contain no runner. `PlaytestTests` drives the same scenarios without rendering as part of `./scripts/check`. Headless success, rendered Simulator timing and pointer-driven touches do not establish physical controls, multi-touch, haptics or enjoyment.

The current preview uses orthographic projection at 35° downward pitch and 45° yaw. The dated [camera comparison](docs/history/prototype-plan-through-build-57.md#camera-pitch-comparison--verified-in-simulator) preserves earlier measurements. Debug keeps a perspective control at the same centred actor scale; Release uses the fixed orthographic view. To compare manually:

```bash
./apple/scripts/play --camera-projection perspective
./apple/scripts/play --camera-projection orthographic
```

To record comparable defensive and boundary/focus moments:

```bash
./apple/scripts/playtest outdoor-defence outdoor-focus --camera-projection perspective
./apple/scripts/playtest outdoor-defence outdoor-focus --camera-projection orthographic
```

Both scripts accept only `perspective` or `orthographic`, forwarding the Debug-only `-LauderCameraProjection` argument. They also retain `--camera-pitch 30.5`, `35` or `40`, forwarding `-LauderCameraPitch`. Release ignores both overrides and uses the working preview's fixed orthographic 35° view. The perspective comparison uses a 24° vertical FOV; orthographic uses a full vertical world span of approximately 14.998 m at 35°. Both retain 45° yaw, matching follow/focus behaviour and centred actor size. Projection selection changes no input or combat rule. Compare corresponding marked phases with their recorded timestamps: screenshot capture is asynchronous, so separate runs do not promise identical poses. The projection comparison adds no orbit, user zoom or alternate playable scene.

The small outdoor/house route is the only playable scene. Pause offers **Resume** and **Restart**; the outcome panel offers immediate Retry. There is no level selector, party switch or weapon bench. Room kills continue exploration; recover the cellar package and reach the outdoor exit to finish. Death Retry resets the package/medical reserve/encounters while retaining an opened shortcut; Pause Restart also closes it. Test-only historical collision geometry is retained without the removed bridge policy. The [prototype plan](docs/prototype-plan.md) records current scope and verification; [bridge history](docs/bridge-prototype-plan.md) retains the earlier evidence.

If the Simulator keeps crashing in Apple's **PosterBoard** at startup, before Lauder launches, create a new Simulator device rather than looking for the cause in Lauder.

On the phone, controllers and touch share one input path, whose controls the [input contract](docs/prototype-plan.md#input-and-interaction-contract) lists. On source changes, cancel old touch captures and require neutral input. Pause keeps the touch surface mounted: even a finger resting at the stick centre must lift before the release gate clears. At an assigned phone checkpoint, check simultaneous stick/button touches, Pause with held fingers, cancellation and source changes on the physical phone. Earlier controller tests and single-pointer Simulator checks do not prove these behaviours on a new build.

Use Simulator for everyday checks and intermediate PRs; the [prototype plan](docs/prototype-plan.md) sets the phone checkpoints. Before declaring each milestone complete, use the baseline iPhone 13 Pro Max to verify its affected controls, movement/collision, camera, Pause/Resume, input release, interruptions and disconnect/reconnect. Measure frame pacing for performance claims. Xbox controllers share the input path but have not been tested on hardware. Simulator timing is not phone evidence. The foreground game stays awake, including Pause, and normal idle locking resumes on leaving it. Record results and remaining gaps in the milestone's pull request.

## World and animation authoring

The [one-room texture pilot](docs/decisions/0027-workshop-texture-pilot.md) exports actual constructed presentation boxes; do not maintain another house layout in Blender. From the repository root:

```bash
./apple/scripts/house-pilot --export-layout --output .local/house-layout
python3 -I -B blender/environments/house-pilot/export.py --layout .local/house-layout/geometry.json --output .local/house-bake --publish
./apple/scripts/house-pilot --output .local/house-comparison
./apple/scripts/play --sprite-pilot --house-textures
```

Use fresh output directories to preserve evidence. Export/capture builds and uses an iOS 27+ Simulator; only the bake needs installed Blender. It runs separately headless, saves/reloads its generated scratch scene and leaves the open Blender document alone. Generated runtime files live in `apple/sources/content/environment`; `./scripts/check` validates their provenance, decoded pixels, bounds and native geometry without Blender. `house-pilot` produces twelve matching live/baked static views; use `./apple/scripts/playtest --sprite-pilot --house-textures` for the ordinary input-driven routes. Static views are not traversal, fade or phone-performance evidence. This Debug experiment does not change default/Release world rendering.

For exterior cutaway regressions, capture all four sides with `./apple/scripts/house-pilot --views outside-east outside-west outside-north outside-south --output .local/exterior-comparison`. These labelled static views use the same stable body-box policy as ordinary presentation; the native outdoor traversal test separately checks runtime cutaway and restoration.

The current outdoor/house geometry is maintained in [DungeonLayout.swift](apple/sources/gameplay/DungeonLayout.swift), shared by collision, stairs and presentation. Change that one layout rather than creating a second Blender copy. The active [architecture](docs/architecture.md) owns the boundaries; no Blender installation is needed to iterate on gameplay rules.

Blender remains the source of the mannequin's saved rig and Actions in [blender/animations/mannequin](blender/animations/mannequin/README.md). Follow that README to rebuild or export poses intentionally, preserve source/export hashes, and validate the committed JSON. Use a separate headless process without saving or changing the open artist scene. The retained `blender/scripts/privacy.py` helper removes local paths from deliberate generated sources; it is not a bridge editor.

The current Release preview prepares the sprite hero and the bounded baked workshop before play. Only the hero and baked sword/shield use sprites; enemies, environment geometry and gameplay remain 3D/rule-owned. See the [current plan](docs/prototype-plan.md#rendering-and-asset-scope), [sprite pipeline](docs/sprite-asset-pipeline.md) and [phone-preview contract](docs/reviews/house-texture-phone-preview.md). Canonical sprite pages/manifest live only in `sprites/atlas/`, which the app target references directly; house outputs live in `apple/sources/content/environment/`. Intermediate frames and comparisons stay in ignored local output. Normal checks validate committed payloads and source fingerprints without Blender, including mutation tests and hosted bundle-byte coverage. Regenerate deliberately in a separate headless process, preserving saved sources and the open artist scene.

Use `./apple/scripts/play --sprite-pilot --house-textures` for the combined candidate and `./apple/scripts/play` for the 3D/live-lit Debug control. `./apple/scripts/playtest --sprite-pilot --house-textures` drives the ordinary routes. The hero atlas has idle, walk, run, slash, held Guard and Dodge across eight headings: 416 frames on three pages. Capture-matched depth replaces the original flat card. Moving Guard, strafe/backward composition, reactions and other unbaked states remain diagnostic, with visible HUD labels. Natural-grip checks measure the hidden 3D reference and do not establish visible sprite contact. The successful-binding HUD identifies the baked workshop only when it actually loads. Loading/failure blocks play without a silent fallback; calibration fixtures, fault injection and per-frame traces remain Debug-only.

The separate `apple/scripts/sprite-probe` takes an existing coordinator-built Debug Simulator app, an already booted iPhone Simulator and fresh private output/probe names. It captures a finite paused calibration without uninstalling user data. Follow the evidence record for pass counts and actual results; failed captures preserve their evidence and require a fresh run. It does not establish actual movement, phone performance or production adoption.

The app disables both PNG compression and PNG text stripping in Debug and Release. Xcode's copy tool otherwise converts a page even when only metadata stripping is enabled, changing its encoded bytes. Preserve these settings and the strict bundle SHA-256/dimension test; source PNGs are generated without text metadata. Texture loading/format/residency is a separate P2/P3 concern, not established by file size or the package hash.

The approved [cleanup record](docs/legacy-cleanup-review.md) retires the bridge editor, model registry, reference exports and historical art from the current tree. To study or run the old bridge, use its [checkpoint](docs/milestones/bridge-prototype.md) in a separate worktree with that revision's instructions and required LFS objects. Do not reinstall the retired extension into the current workflow.

## TestFlight builds

TestFlight builds use the app ID `com.ronildo.lauder` and the maintainer's paid team, which is passed at archive time with `DEVELOPMENT_TEAM` and kept out of the repository. Archive the Release configuration for `generic/platform=iOS` with automatic signing and `-allowProvisioningUpdates`, then upload with `xcodebuild -exportArchive` and an export-options file whose method is `app-store-connect` and destination `upload`. Each upload needs a build number not used before for its version. The committed `CURRENT_PROJECT_VERSION` selects the intended build; discover and choose an unused number before its review and upload. Internal testers receive each build automatically, and the pause menu shows which one they are playing, such as **Lauder 0.1.0 (14)**. Upload only with the maintainer's go-ahead.

An existing App Store Connect API upload key can authenticate both archive and export/upload. Pass `-authenticationKeyPath "$LAUDER_ASC_KEY_PATH"`, `-authenticationKeyID "$LAUDER_ASC_KEY_ID"`, `-authenticationKeyIssuerID "$LAUDER_ASC_ISSUER_ID"` and `-allowProvisioningUpdates`; these variables refer to private local values, never committed credentials. Identify the existing authorised key rather than choosing arbitrarily if several exist. API authentication does not depend on Xcode's saved Apple-account session or a connected phone; signing material must still match the selected team. Keep keys, JWTs and full signing logs private.

Discover Lauder's own App Store Connect record by bundle ID, and inspect both build records and accepted/processing build uploads before selecting and committing a number. Record the source commit and verify the signed archive's bundle ID, version/build, team and symbols. A previous archive is reusable only when its source is correct and its number remains unused. Upload for internal TestFlight testing using Lauder's distribution settings; preserve existing tester membership. Completion requires successful Apple processing and verified availability to the existing intended groups, not only a successful upload command. An explicit assignment may authorise a sequence of reviewed merges and TestFlight deliveries; do not request the same approval at every milestone or treat Simulator delivery as physical-playtest evidence. The [current prototype plan](docs/prototype-plan.md) and [dungeon decision](docs/decisions/0023-basic-rig-dungeon-prototype.md) define the active scope.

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

The active outdoor/house prototype keeps Swift world geometry and checked Blender mannequin poses, with generated hero sprites and a bounded workshop texture preview. The bridge editor and its reference assets are historical checkpoint material under the [approved cleanup](docs/legacy-cleanup-review.md). See the [engine decision](docs/decisions/0001-engine.md), historical [ADR 0002](docs/decisions/0002-blender-source-of-truth.md) and current [dungeon decision](docs/decisions/0023-basic-rig-dungeon-prototype.md).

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

`apple/sources/` and `apple/tests/` are Xcode folder-synchronised groups, so Swift files and current runtime JSON/WAV/PNG resources join their targets automatically. The app target also synchronises `sprites/atlas/`, and Xcode copies every file in that folder into the bundle root under the same name. It holds only the generated hero manifest and pages; the recipe, tools and notes stay beside it in `sprites/`. Historical bridge assets have been removed from the current tree; no authored Blender file is packaged. The app target does not copy `apple/sources/app/Info.plist` as a resource, since the build uses it as the typed input to the bundle's plist. Review target membership when adding other non-runtime files beneath either folder, so authoring files are not copied into the app. The canonical sprite manifest, three hero PNG pages and workshop resources have explicit preflight, resource-contract and built-bundle coverage as described in the [sprite pipeline](docs/sprite-asset-pipeline.md). Keep new runtime outputs within those checks rather than copying authoring sources or scratch renders into the target.

Keep signing credentials, API keys, personal device identifiers, local account information, generated builds and caches out of the repository.

### Sealed section comparison

The bounded [cutaway pilot](docs/decisions/0029-sealed-section-cutaway-pilot.md) uses `./apple/scripts/house-pilot` with labelled `outside-corner`, `outside-near`, `outside-far`, `tall-near`, `tall-far` and `passage-near` views. Add `-closed` for the unreduced control; fixture `-base` and `-uniform` variants compare reduction levels and cap tones. Doorway views `door-clear`, `door-body`, `door-threshold` and `door-entered` compare panel/body alignment. Run `--help` for the complete inventory. Fixture views use live opaque materials, not an invented baked arm. Output records actual cut levels, room eligibility and ownership errors. Static captures remain distinct from ordinary gameplay routes and phone performance evidence.

Run `./apple/scripts/playtest outdoor-cutaway --sprite-pilot --house-textures` for the ordinary six-checkpoint circuit around the house. Every frame checks sealed interior content and opaque enabled architecture; CSV traces include room eligibility and the actual house cut height.
