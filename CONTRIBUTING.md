# Contributing to Lauder

Read the [README](README.md), [architecture](docs/architecture.md), [prototype plan](docs/prototype-plan.md) and [asset pipeline](docs/sprite-asset-pipeline.md). The [walkthrough](docs/gameplay-script.md) owns the player experience. Historical story/bridge documents are references, not current assignments. Coding agents also follow [AGENTS.md](AGENTS.md).

A maintainer assignment authorises its stated work. Keep changes small and use existing patterns. New engine/architecture/scope choices require an explicit assignment or decision; reviewer suggestions alone do not authorise them. Use focused branches and pull requests, with extra worktrees under ignored `.local/worktrees/`. Communicate cross-review through GitHub, identify the posting agent/role, and address findings with a fix or reasoned disagreement. Merges, releases and planned phone checks retain their applicable go-ahead.

Keep each implementation PR to one milestone, phase or assignment, or smaller. Describe the problem, resulting behaviour and actual validation. AI-assisted contributions have the same correctness and provenance requirements; the person submitting the work remains responsible for reviewing it.

## Git LFS and cloning

Use Git LFS for the formats and explicit paths in [`.gitattributes`](.gitattributes). For a new clone:

```sh
git lfs install
git clone https://github.com/RonildoBraga/lauder.git
cd lauder
git lfs pull
```

For an existing clone, run `git lfs install` and `git lfs pull` from the repository. Without downloaded payloads, files may be small pointers. Inspect `git lfs ls-files` before opening assets. Ask before installing missing tooling.

PNG/JPEG and other binary image/texture formats without a format-wide LFS rule require an explicit-path LFS rule above **1 MiB (1,048,576 bytes)**; files at or below that threshold stay in ordinary Git. Existing format-wide rules apply regardless of size. Binary `.usd` needs an explicit-path rule at any size; text `.usd` stays in ordinary Git. Check byte counts with `wc -c < path/to/asset` and the filter with `git check-attr filter -- path/to/asset` before committing.

Binary revisions and downloads consume the owner's account-wide LFS allowance. Keep usage and billing details private. If uploads are blocked, stop and report it; do not bypass LFS with ordinary Git, buy storage or change billing budgets without explicit maintainer authorisation.

## Assets and attribution

Original contributions are submitted under the [MIT licence](LICENSE). Third-party art, audio, fonts and models need their source, applicable licence and required attribution, so maintainers can verify redistribution rights. Downloadable or AI-generated assets are not automatically suitable for redistribution.

Keep each asset's editable source, deliberate delivery export and provenance note together in the repository, following the pipeline's canonical paths. Record creator/source URL, licence, attribution, file sizes and how the export was produced; use LFS where required. Keep generated builds and caches out of source control. The [asset pipeline](docs/sprite-asset-pipeline.md) owns production paths, and the [sound library](sounds/README.md) records contributed audio terms.

## Naming conventions

Use lowercase manually maintained folders, with hyphens where needed. Swift filenames use PascalCase; documentation/scripts use lowercase kebab-case. Importable Python helpers use snake_case. Preserve conventional/tool-owned names such as README.md, CONTRIBUTING.md, AGENTS.md, LICENSE, Info.plist and Lauder.xcodeproj. Targets/modules/products remain Lauder and LauderTests.

Keep platform responsibilities separate: `apple/` for runtime/tests/tools, `blender/` for editable sources/exporters, `sprites/` for capture/packing and canonical images, `sounds/` for the validated library, and `docs/` for current contracts/evidence. Do not package authoring files or scratch output.

## Validation

Use Xcode 27.2, an iOS 27 or later iPhone Simulator and downloaded Git LFS payloads. Run from the repository root:

```sh
./scripts/check
```

The check validates current source/resource declarations, level/pose/image/light-field outputs, provenance, sampler compilation, sounds/app icon and the downloaded sound library. It runs portable release/recording contracts, selected-toolchain `swift format`, builds the shared scheme and executes hosted Swift Testing. It separately builds optimized Release and runs actual sprite startup/Bundle asset tests; a Debug import or configured CI job is not a Release pass.

The script prefers an already booted eligible simulator, otherwise selects one deterministically. `DEVELOPER_DIR` selects a side-by-side Xcode; `LAUDER_DESTINATION` overrides the destination. Physical-device signing values remain local. Success removes the check's temporary products; failures retain logs/result bundles and print their location. Diagnose failures rather than relaxing checks or reporting a cancelled run as a pass.

Normal checks require no signing credentials or running Blender. Missing LFS payloads have recovery instructions. Keep Swift 6, Swift Testing and `apple/.swift-format`. For docs, verify relative links and current claims. Source tests, rendered routes, human feedback and physical performance establish different results.

## Play and rendered routes

```sh
./apple/scripts/play
./apple/scripts/playtest --list
./apple/scripts/playtest outdoor-journey outdoor-defence outdoor-recovery outdoor-focus
```

Debug and Release use the same sprite renderer; there is no renderer-selection flag or native fallback. Use WASD movement, F Attack, Q Guard, Space Dodge, Tab Focus, Shift Sprint, E menu confirm and Escape Pause/Resume. Enable **Capture Keyboard** in Device Hub; holding Escape releases capture. Controller enumeration has not established live Simulator stick delivery, so use keyboard for everyday testing.

Scripted routes send ordinary input through shared rules and record marked screenshots, video and trace/summary evidence under `.local/`. They cover gameplay, doorway navigation, pursuit, visibility and recovery; they do not establish physical multitouch, controller forwarding, enjoyment or phone efficiency. Keep exact current results in the plan rather than duplicating inventories here.

At an authorised phone milestone, verify affected controller/touch behaviour, visibility and lifecycle. Preserve captures through Pause until every finger lifts, including centred-stick contacts. Session/source changes cancel commands and require neutral input. The foreground game stays awake, Pause included, and leaving restores normal locking. Keep performance claims tied to real phone evidence and recorded conditions.

If Apple's Simulator PosterBoard crashes before Lauder launches, use a fresh Simulator device; that failure alone is not an app crash.

## World and animation authoring

Blender is the editable authority. Follow the [house guide](blender/levels/house/README.md) for complete-floor inspection and explicit shell updates, and the [animation guide](blender/animations/mannequin/README.md) for rig/Actions. Edit the connected exterior-wall mesh with real door/window holes; its hidden delivery pieces are generated, not manually assembled. Keep the floor, roof and internal partitions separate. Preserve the ground-floor footprint, clear routes and stable ownership. The one-floor prototype has no stairs or additional storeys. Editor inspection presets must not change exported data.

Use the installed Blender executable (shown as `blender` below) in a separate headless process. Never save or replace the open artist document as a test/export side effect. Use fresh scratch directories, preserve failed evidence and deliberately publish only validated outputs:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/levels/house/export.py -- --publish
python3 -I -B blender/levels/house/verify.py
python3 -I -B blender/levels/house/test-level.py
```

Normal export consumes the saved source; it does not repair stale shell geometry. For source/exporter changes, run the headless exporter/shell checks in the house guide. The shared privacy helper strips private local paths from deliberate generated sources. Keep asset licences and provenance.

## Sprite capture and lighting

The [pipeline](docs/sprite-asset-pipeline.md) defines fixed camera/scale, pose/depth/alpha semantics, source receipts, baked lighting and limits. Freeze producer inputs before final capture. Do not edit fingerprints to relabel old images, duplicate a layout in Swift, reduce animation coverage silently or raise a failed budget without review.

Bake the small actor-colour field from the saved house lighting first:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/bake.py -- --output .local/sprite-lighting --publish
```

Actor production uses the shared capture tool:

```sh
python3 -I -B sprites/scripts/export.py --actor hero --output .local/sprites/hero-capture --publish
python3 -I -B sprites/scripts/export.py --actor sentry --output .local/sprites/sentry-capture --publish
```

Export actual runtime-resolved house geometry, then capture placed owners with the saved lighting source:

```sh
./apple/scripts/house-pilot --export-sprites --output .local/house-layout
python3 -I -B sprites/scripts/house-export.py --layout .local/house-layout/geometry.json --output .local/house-capture --publish
```

Use fresh output directories. The export bridge requires world/pose data before atlas loading; it is not another authoring surface. The house capture preserves static physical light blocking while excluding moving objects and camera-cut state. The baked light field supplies approximate actor tint, not physical relighting.

`house-pilot --views` provides production static visibility captures; run `--help` for supported views. Ordinary input-driven routes separately verify transitions/restoration. Retired workshop/native/candle comparison commands are not required for production. The retained [sprite guide](sprites/README.md) and [lighting guide](blender/lighting/house/README.md) own exact current tool options and independent validators.

Xcode flattens canonical atlas resources into the Bundle, so basenames must be globally unique. Keep PNG compression/text stripping disabled. Register new runtime outputs in preflight, declaration contracts and actual Bundle tests. Source image allocation, decoded copies, mesh buffers and runtime GPU residency are different measurements.

## Sounds and app icon

The current five generated combat sounds and app icon are validated against their generators. Downloaded CC0/CC BY candidates live in the [sound library](sounds/README.md), checked against its manifest and not packaged until assigned. Preserve required attribution; do not silently replace sounds or restore the retired bridge audio engine. The separate #330 investigation does not authorise adopting its draft experiments.

## TestFlight builds

Use the [`apple/scripts/testflight` entry point](apple/scripts/testflight), implemented by the [release tooling](apple/scripts/testflight_release.py), with its local Python dependency file `apple/scripts/requirements-release.txt`. Ask before installing missing tooling; ordinary app checks need no release dependencies.

After the applicable release go-ahead, use a fresh private `.local/` delivery directory. Discover accepted/processing reservations first; commit an unused build number and finish review before archive. Replace `REVIEWED_COMMIT_SHA` with the completed-review source:

```sh
python3 apple/scripts/testflight discover --output .local/testflight/delivery
python3 apple/scripts/testflight archive --output .local/testflight/delivery --reviewed-commit REVIEWED_COMMIT_SHA
python3 apple/scripts/testflight upload --output .local/testflight/delivery
python3 apple/scripts/testflight status --output .local/testflight/delivery
python3 apple/scripts/testflight wait --output .local/testflight/delivery --timeout 600
```

Normal archive requires clean `main` and the exact reviewed tree. Only an explicitly authorised pre-merge internal preview may add `--reviewed-preview` to **archive** on a clean named non-main branch; other commands reject that option and use the recorded context. Do not upload an arbitrary checkout or reuse another app's archive/scripts. Inspect status and private logs after an interrupted/attempted upload; do not erase receipts or replay it automatically.

Use Lauder's bundle ID `com.ronildo.lauder` and its own App Store Connect record. Discover both accepted/processing uploads and builds before selecting an unused version/build. Archive Release for generic iOS with the authorised team, automatic signing and `-allowProvisioningUpdates`. API credentials can authenticate archive/export with `-authenticationKeyPath`, `-authenticationKeyID` and `-authenticationKeyIssuerID`; keep values, private keys, JWTs and full signing logs local.

The workflow runs the standard check, verifies signed bundle/version/team/symbols and required resource isolation, uploads with Lauder's distribution settings and waits for Apple. Completion requires successful Apple processing and availability to existing intended TestFlight groups, not just command exit 0. Do not change tester membership, pricing or public availability, or submit an App Store review under a TestFlight assignment.

Preserve user data on direct updates: no uninstall/reset. Keep release evidence source-bound and separate from physical acceptance. Public docs use relative paths and omit private devices, account details and credentials.
