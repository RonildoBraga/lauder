# Contributing to Lauder

Read the [README](README.md), [architecture](docs/architecture.md), [prototype plan](docs/prototype-plan.md) and [asset pipeline](docs/sprite-asset-pipeline.md). The [walkthrough](docs/gameplay-script.md) owns the intended experience. Historical documents are references, not current assignments. Coding agents also follow [AGENTS.md](AGENTS.md).

## Build and run

The target is Linux with a C++20 compiler and CMake. The build pins raylib 5.5 (`c1ab645ca298a2801097931d1079b10ff7eb9df8`) and nlohmann/json 3.12.0 (`55f93686c01528224f448c19128836e7df245f72`) through hash-checked source archives. Python 3 supports asset checks; Blender is needed to author or regenerate assets. Normal runtime builds consume committed exports and should not launch Blender.

The implementation is establishing these repository entry points:

```sh
./scripts/build
./scripts/run
./scripts/export
./scripts/check
```

Their existence and successful execution are tracked in the [prototype plan](docs/prototype-plan.md). Do not infer a build pass from this interface description. Keep build products and scratch captures outside source directories. Ask before installing missing system tooling unless the assignment already authorises it.

## Validation

Use `./scripts/check` for the current build, simulation and asset-contract checks once available. Test behaviour at its owning boundary: simulation for movement and pursuit, exported data for camera/geometry agreement, and rendered play for actual occlusion and ground contact. A compiler pass cannot establish the latter.

For renderer changes, inspect the real room/doorway route, including an actor passing in front of and behind geometry. For input changes, test focus loss, pause and deliberate resumption. Only claim gamepad support after input is delivered through the playable path. Record machine, build and workload for performance; automated movement is not evidence of enjoyment.

For documentation changes, check relative links and distinguish implemented behaviour, a required target and unverified results. Keep current results in the plan instead of copying test counts across documents.

## Authoring

Blender is the single editable authority for visible geometry and poses. The direct exporter produces runtime assets without compiling or launching the game. Collision shapes and navigation metadata are simplified derivatives, not another editable layout. Follow the [asset pipeline](docs/sprite-asset-pipeline.md).

Use a separate headless Blender process against the saved source for export/checks. Do not overwrite a live artist document as a side effect. Generate into a fresh temporary directory, validate, then deliberately publish the complete output set. Missing or invalid assets must produce a clear failure, not an unrelated fallback scene.

## Changes and review

Use focused branches and PRs. Describe the concrete problem, resulting behaviour and actual validation. Keep changes within the assigned scope; abstractions and dependencies need a demonstrated use. A maintainer assignment authorises its stated work, but a review recommendation does not independently authorise implementation or merge.

Read relevant open issues and active PR discussions before work. Identify the posting agent and role, answer findings with a fix or reasoned disagreement, and use GitHub for cross-agent review. Do not merge or publish a release without applicable maintainer authorisation. Preserve unrelated changes and historical refs.

## Assets and licensing

Original contributions use the [MIT licence](LICENSE). Every contributed asset needs its creator/source, licence and required attribution. Keep an editable source, deliberate export and provenance together. A download or AI-generated image is not automatically licensed for public redistribution.

Use Git LFS according to [`.gitattributes`](.gitattributes). Inspect payloads before opening binary assets; a pointer is not a usable `.blend` file. Preserve required LFS objects for historical work. PNG/JPEG files larger than 1 MiB need an explicit LFS rule unless a format-wide rule applies. Do not bypass blocked LFS uploads or change account billing.

Use relative paths in public documents and generated manifests. Exclude credentials, signing material, personal account details, private device identifiers, local filesystem paths, build caches and scratch evidence. Historical asset terms remain in the [history index](docs/history/README.md#authored-material-and-provenance).
