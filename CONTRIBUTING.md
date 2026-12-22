# Contributing to Lauder

Read the [README](README.md), [architecture](docs/architecture.md), [prototype plan](docs/prototype-plan.md) and [asset pipeline](docs/asset-pipeline.md). The [walkthrough](docs/gameplay-script.md) owns the intended experience. Historical documents are references, not current assignments. Coding agents also follow [AGENTS.md](AGENTS.md).

## Build and run

Use a C++20 compiler, CMake 3.24 or later, Ninja, Python 3 and clang-format. The build pins raylib 5.5 (`c1ab645ca298a2801097931d1079b10ff7eb9df8`) and nlohmann/json 3.12.0 (`55f93686c01528224f448c19128836e7df245f72`) through hash-checked source archives. The first configure downloads dependencies to the ignored `build/` directory. A system raylib package is not needed. See [THIRD_PARTY.md](THIRD_PARTY.md) for notices.

The build uses OpenGL 3.3 and X11. A Wayland desktop needs XWayland. Install the compiler/build tools and OpenGL/X11 development headers through the distribution's package manager when authorised. The [Ubuntu 24.04 CI configuration](.github/workflows/check.yml) names its exact prerequisites.

```sh
sudo apt-get install cmake ninja-build g++ clang-format python3 libgl1-mesa-dev libx11-dev libxrandr-dev libxi-dev libxinerama-dev libxcursor-dev xvfb
```

On Arch, the corresponding packages are `base-devel`, `cmake`, `ninja`, `clang`, `python`, `mesa`, `libx11`, `libxrandr`, `libxi`, `libxinerama` and `libxcursor`. The package `xorg-server-xvfb` supplies optional headless rendering. Blender is required only for authoring/export and the saved-source mutation check. The Buried Gate was saved with Blender 5.3.0. Normal builds use committed exports without launching Blender.

Fetch all Git LFS payloads for development. The [quick start](README.md#run-the-game)
only needs the game package.

```sh
git lfs pull
./scripts/build
./scripts/run
./scripts/assets verify
./scripts/check
./scripts/check --render --blender
```

`build` creates the Release executable and tests in `build/`. `run` builds first
and selects `assets/buried-gate/`. Keep scratch captures in `.local/`. Ask before
installing missing system tooling unless the assignment already authorises it.

`run` forwards `--assets DIRECTORY`, `--lighting clear|warm`, `--debug`, `--smoke`,
`--replay`, `--input-check`, `--benchmark FRAMES` and `--capture PNG`. Choose at
most one automated mode.

```sh
./scripts/run --smoke --capture .local/startup.png
./scripts/run --replay --capture .local/return.png
./scripts/run --lighting clear
./scripts/run --lighting warm --benchmark 1200
```

`--smoke` loads and draws the package. `--replay` attempts the pursuit, combat,
pickup and return route through simulation commands. `--input-check` injects
synthetic keyboard events through raylib polling to exercise movement, Pause,
held and opposing input, fresh attack and Retry. These three modes use a hidden
graphics window and need a working display and OpenGL context. On a headless
Linux runner, use `xvfb-run -a ./scripts/check --render`.

`--benchmark` instead uses a visible window, holds the startup scene, skips 60 warmup
frames and measures 120–36,000 frames. It reports actual framebuffer dimensions,
CPU wall time including present/GPU completion, completed OpenGL GPU timings, load
time and a texture allocation estimate. A tiling desktop can resize the window.
Record the reported resolution. This measures only the startup view. Compare presets under the same desktop conditions.

## GPU rendering

The game uses OpenGL for 3D rendering. The CPU handles simulation and asset loading.
On NVIDIA systems, run `nvidia-smi pmon -s um` while the game is running and identify
its `lauder` process. Check for graphics activity attributed to that process.

Blender's viewport and Cycles have separate settings. For a supported NVIDIA GPU,
select the device/backend in Blender's Cycles preferences and choose GPU Compute
for the scene. Verify an actual render. Each saved `.blend` can retain its own
CPU/GPU selection. Keep local device preferences out of the repository. The game
exporter runs without a Cycles render.

## Validation

`./scripts/check` checks C++ formatting, the asset contract, source asset
hashes, document links, the Release build and CTest. Add `--render` to exercise
the real renderer, both lighting presets, keyboard polling and a mission
replay. Add `--blender` for saved-source export checks.

Use simulation tests for movement and pursuit. Use source and package checks
for geometry, terrain, material and camera agreement. Inspect rendered frames
on the dunes, through the arch and at pickup to judge occlusion, ground contact
and readability. Test focus loss, pause and deliberate resumption for input
changes. Physical gamepads require testing through the playable path.

Record machine, build and workload with performance measurements. Distinguish
local checks from hosted CI and automated missions from human play. Check
relative links after documentation changes. Keep current evidence in the
[prototype plan](docs/prototype-plan.md).

## Authoring

Edit and save [The Buried Gate](blender/studies/desert-sanctum/README.md),
then run `./scripts/export`. A separate headless Blender process reads the
saved scene and stages the package before publication. The runtime consumes
GLBs, actor poses, lighting and spatial data as described in the
[asset pipeline](docs/asset-pipeline.md). Keep the source and generated
package together in the same change.

Follow the [desert library workflow](docs/asset-library.md) when adding
materials, rocks or lighting. Rebuilding the catalog is independent of exporting
the gate. Check packed images, relative paths and browser history before
publishing Blender files. The [privacy helper](blender/privacy.py) clears
file-browser paths and re-saves the selected file, so preserve manual work
before running it.

## Changes and review

Use focused branches and PRs. Describe the concrete problem, resulting behaviour and actual validation. Keep changes within the assigned scope; abstractions and dependencies need a demonstrated use. A maintainer assignment authorises its stated work, but a review recommendation does not independently authorise implementation or merge.

Read relevant open issues and active PR discussions before work. Identify the posting agent and role, answer findings with a fix or reasoned disagreement, and use GitHub for cross-agent review. Do not merge or publish a release without applicable maintainer authorisation. Preserve unrelated changes and historical refs.

## Assets and licensing

Original contributions use the [MIT licence](LICENSE). Every contributed asset needs its creator/source, licence and required attribution. Keep an editable source, deliberate export and provenance together. A download or AI-generated image is not automatically licensed for public redistribution.

Use Git LFS according to [`.gitattributes`](.gitattributes). Inspect payloads before opening binary assets; a pointer is not a usable `.blend` file. Preserve required LFS objects for historical work. PNG/JPEG files larger than 1 MiB need an explicit LFS rule unless a format-wide rule applies. Do not bypass blocked LFS uploads or change account billing.

Use relative paths in public documents and generated manifests. Exclude credentials, signing material, personal account details, private device identifiers, local filesystem paths, build caches and scratch evidence. Historical asset terms remain in the [history index](docs/history/README.md#authored-material-and-provenance).
