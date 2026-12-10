# Contributing to Lauder

Read the [README](README.md), [architecture](docs/architecture.md), [prototype plan](docs/prototype-plan.md) and [asset pipeline](docs/asset-pipeline.md). The [walkthrough](docs/gameplay-script.md) owns the intended experience. Historical documents are references, not current assignments. Coding agents also follow [AGENTS.md](AGENTS.md).

## Build and run

Use a C++20 compiler, CMake 3.24 or later, Ninja, Python 3 and clang-format. The build pins raylib 5.5 (`c1ab645ca298a2801097931d1079b10ff7eb9df8`) and nlohmann/json 3.12.0 (`55f93686c01528224f448c19128836e7df245f72`) through hash-checked source archives. The first configure needs network access; dependencies are cached under ignored `build/`. A system raylib package is not needed. See [THIRD_PARTY.md](THIRD_PARTY.md) for notices.

The current build uses OpenGL 3.3 and X11; a Wayland desktop needs XWayland. Install the compiler/build tools and OpenGL/X11 development headers through the distribution's package manager when authorised. The [Ubuntu 24.04 CI configuration](.github/workflows/check.yml) names its exact prerequisites:

```sh
sudo apt-get install cmake ninja-build g++ clang-format python3 libgl1-mesa-dev libx11-dev libxrandr-dev libxi-dev libxinerama-dev libxcursor-dev xvfb
```

On Arch, the corresponding packages are `base-devel`, `cmake`, `ninja`, `clang`, `python`, `mesa`, `libx11`, `libxrandr`, `libxi`, `libxinerama` and `libxcursor`; `xorg-server-xvfb` supplies optional headless rendering. Blender is required only for authoring/export and the saved-source mutation check. The first package was generated with Blender 5.3.0. Normal builds use committed exports without launching Blender.

Repository entry points:

```sh
./scripts/build
./scripts/run
./scripts/export
./scripts/assets verify
./scripts/export-library
./scripts/check
./scripts/check --render --blender
```

`build` creates the Release executable and tests in `build/`. `run` builds first and selects `assets/prototype/`. `export` reads the saved scene and replaces its generated mesh package only after success. Keep scratch captures in `.local/`. Ask before installing missing system tooling unless the assignment already authorises it.

`run` forwards `--assets DIRECTORY`, `--lighting clear|warm`, `--debug`, `--smoke`, `--replay`, `--input-check`, `--benchmark FRAMES` and `--capture PNG`. Choose at most one automated mode. For example:

```sh
./scripts/run --smoke --capture .local/startup.png
./scripts/run --replay --capture .local/return.png
./scripts/run --assets assets/desert-lookdev --lighting warm
./scripts/run --assets assets/desert-lookdev --lighting warm --benchmark 1200
```

`--smoke` loads and draws the package; `--replay` completes the pursuit/fight/package/return route through simulation commands and also saves `doorway.png` and `package.png` beside the requested capture. `--input-check` injects synthetic raylib keyboard events through normal polling to check movement, Pause, held/opposing-input suppression, fresh attack and Retry. It does not operate a physical keyboard. Automated modes create a hidden graphics window and need a working display/OpenGL context. On a headless Linux runner, use `xvfb-run -a ./scripts/check --render`.

`--benchmark` instead uses a visible window, holds the startup scene, skips 60 warmup
frames and measures 120–36,000 frames. It reports actual framebuffer dimensions,
CPU wall time including present/GPU completion, completed OpenGL GPU timings, load
time and a texture allocation estimate. A tiling desktop can resize the window;
record the reported resolution. The static workload is not a mission or sustained
performance test. Compare presets under the same desktop conditions.

## GPU rendering

The game uses OpenGL for 3D rendering; simulation and asset loading remain CPU work.
On NVIDIA systems, run `nvidia-smi pmon -s um` while the game is running and identify
its `lauder` process. A process-specific graphics entry/activity is useful evidence;
GPU availability or aggregate desktop activity alone does not establish game usage.

Blender's viewport and Cycles have separate settings. For a supported NVIDIA GPU,
select the device/backend in Blender's Cycles preferences and choose GPU Compute
for the scene. Verify an actual render: each saved `.blend` can retain its own
CPU/GPU selection. Keep local device preferences out of the repository. The game
exporter now only evaluates meshes and writes files, so it does not use Cycles or
need a GPU render.

## Validation

`./scripts/check` checks C++ formatting, portable export/material contracts, source asset hashes, document links, the Release build and CTest simulation/exported-scene tests. `--render` adds actual startup, synthetic keyboard-path and mission replay checks for the coloured prototype, plus both material lighting presets and its replay. `--blender` enables actual saved-source controls for geometry/collision and material edits, actor origin/pose/privacy handling, and preservation of unrelated output files, including a textured export and rejected missing-UV edit. Ordinary checks report those optional controls as skipped.

Test behaviour at its owning boundary: simulation for movement/pursuit, exported data for camera/geometry agreement, and rendered play for actual occlusion/ground contact. A compiler pass cannot establish the latter. The CI workflow's existence does not establish a remote CI pass; report local and hosted results separately.

For renderer changes, inspect the real room/doorway route, including an actor passing in front of and behind geometry. For input changes, test focus loss, pause and deliberate resumption. Only claim gamepad support after input is delivered through the playable path. Record machine, build and workload for performance; automated movement is not evidence of enjoyment.

For documentation changes, check relative links and distinguish implemented behaviour, a required target and unverified results. Keep current results in the plan instead of copying test counts across documents.

## Authoring

Blender is the single editable authority for visible geometry and poses. The direct exporter produces coloured meshes and spatial data without rendering sprites, compiling or launching the game. The prototype transfers material viewport/base colours and normals; arbitrary Blender shader graphs are not runtime materials. Collision shapes and navigation metadata are simplified derivatives, not another editable layout. Follow the [asset pipeline](docs/asset-pipeline.md).

The separate [desert library workflow](docs/asset-library.md) prepares supported
image-based metallic/roughness materials and lighting. `scripts/export-library`
reads its saved `lookdev.blend` without saving it, stages GLBs, actor poses and HDR
presets, then publishes only after validation. Keep manual art experiments in separate
files before rebuilding the generated library scenes. No source downloads or Blender
renders occur during normal game startup.

Edit and save `blender/prototype/prototype.blend`, then run `./scripts/export`. Its exporter uses a separate headless Blender process and stages output before publication. It never saves the source. See the [authoring contract](blender/prototype/README.md), including source privacy cleanup. `create.py` recreates the original scene and must not run over ordinary authored edits. Missing or invalid assets must produce a clear failure, not an unrelated fallback scene.

## Changes and review

Use focused branches and PRs. Describe the concrete problem, resulting behaviour and actual validation. Keep changes within the assigned scope; abstractions and dependencies need a demonstrated use. A maintainer assignment authorises its stated work, but a review recommendation does not independently authorise implementation or merge.

Read relevant open issues and active PR discussions before work. Identify the posting agent and role, answer findings with a fix or reasoned disagreement, and use GitHub for cross-agent review. Do not merge or publish a release without applicable maintainer authorisation. Preserve unrelated changes and historical refs.

## Assets and licensing

Original contributions use the [MIT licence](LICENSE). Every contributed asset needs its creator/source, licence and required attribution. Keep an editable source, deliberate export and provenance together. A download or AI-generated image is not automatically licensed for public redistribution.

Use Git LFS according to [`.gitattributes`](.gitattributes). Inspect payloads before opening binary assets; a pointer is not a usable `.blend` file. Preserve required LFS objects for historical work. PNG/JPEG files larger than 1 MiB need an explicit LFS rule unless a format-wide rule applies. Do not bypass blocked LFS uploads or change account billing.

Use relative paths in public documents and generated manifests. Exclude credentials, signing material, personal account details, private device identifiers, local filesystem paths, build caches and scratch evidence. Historical asset terms remain in the [history index](docs/history/README.md#authored-material-and-provenance).
