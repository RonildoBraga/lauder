# ADR 0039 — small Linux prototype

**Date:** 10 December 2026. **Status:** accepted maintainer assignment; implementation and validation tracked in the [prototype plan](../prototype-plan.md).

**Presentation superseded:** [ADR 0040](0040-full-3d-isometric.md) replaces the baked-image and heading-capture requirements below with full 3D rendering. The platform, ownership and gameplay scope remain active. The original decision is retained here as history.

## Assignment

The maintainer stated in project chat on 10 December 2026 (no public permalink):

> Let’s proceed with C++ and raylib. Build the small Linux prototype with a direct Blender export, one room, a doorway, a hero and a pursuing enemy. Preserve the existing project in Git but first update the documentation and code to remove everything that is stale and no longer used so we have clean project and organized accordingly

This authorises the Linux prototype and retirement of obsolete active code/documentation. It does not authorise deleting Git history, other branches/worktrees, private evidence, GitHub discussions or required historical LFS objects.

After confirming local operation, the maintainer stated in the same project chat on 10 December 2026:

> This is now the original project so we should merge to main

This authorises merging [PR #364](https://github.com/RonildoBraga/lauder/pull/364) into `main` and establishes the Linux implementation as the primary project. The previous Apple implementation remains preserved history. No release is authorised by this decision.

## Decision

Use C++20 and a pinned raylib dependency for a small Linux runtime built specifically for this game. Blender owns editable geometry, poses and the fixed camera. Export runtime geometry, baked images and simplified spatial data directly from Blender; eliminate the former runtime-to-Blender geometry round trip.

Start with one room and doorway, one player-controlled hero and one pursuing enemy. Keep collision and small-grid navigation independent of presentation. Put unlit baked images on corresponding geometry and use normal depth testing with correct transparency. Prove the actual doorway route before adding content.

Use `src/`, `tests/`, `blender/prototype/`, `assets/prototype/` and `scripts/build`, `scripts/run`, `scripts/export`, `scripts/check`. CMake owns the build/dependency pin. Blender remains the editor; a general game engine/editor framework is outside scope.

## Supersession and preservation

This replaces Apple/Swift/RealityKit platform/build requirements, previous sprite packaging, phone validation gates and multistorey gameplay scope for the active branch. Earlier decisions, sources, reports, assets and narrative material remain at checkpoint `def15c97a360c7e94546c60b65a1f748a02df44b`, linked from [history](../history/README.md). Existing unmerged PRs retain their own branches/discussions.

Carry forward useful ownership principles, not an obligation to port every feature or test. Apple rendering/gameplay results do not validate the new runtime. C++ and direct rendering control do not automatically solve sprite occlusion or prove better performance; those need actual Linux evidence.
