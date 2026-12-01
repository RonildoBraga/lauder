# ADR 0024 — outdoor exploration, sprint and layered house

**Date:** 29 November 2026. **Status:** implemented in [PR #265](https://github.com/RonildoBraga/lauder/pull/265); source CI, local check, five recorded routes and Claude review pass; focused readability follow-up [#267](https://github.com/RonildoBraga/lauder/pull/267) passes local checks and recordings, with [captures ready for recheck](../reviews/outdoor-readability/README.md) in [#266](https://github.com/RonildoBraga/lauder/issues/266). **Delivery:** [internal TestFlight 0.1.0 (50)](../history/prototype-plan-through-build-57.md#internal-testflight-build-50--available). **Tracking:** [issue #263](https://github.com/RonildoBraga/lauder/issues/263).

**Later amendment:** the maintainer’s [free-traversal decision #293](https://github.com/RonildoBraga/lauder/issues/293) supersedes the initial restriction on fighting/sprinting on stairs and isolated single-floor encounters. The same house geometry now supports per-actor ramp traversal and persistent simultaneous pursuit; see the [current architecture](../architecture.md). Original implementation and release evidence below remain historical.

**Later authoring amendment:** [ADR 0031](0031-blender-level-authoring.md) assigns the saved Blender house as the editable source for the existing layout, visual hierarchy and section metadata. The first migration preserves gameplay; the [current plan](../prototype-plan.md) owns its validation status. Original implementation/release evidence below is unchanged.

## Authority and scope

After the build 49 dungeon preview, the maintainer requested running, outdoor exploration, plausible building interiors, multiple storeys/cellars and automatic overhead visibility. They accepted the bounded recommendation with “Proceed with your recommendations, write a git issue and watch for Claude feedbacks” (project chat; no public permalink).

Build one small greybox area and one house, rather than a streamed open world. Keep the single hero, basic mannequin, deliberate combat, Swift/RealityKit and the selected 35° pitch/45° yaw orthographic camera. The house has a ground floor, upper room and cellar connected by authored stairs. Two routes, a useful recovery find and a return shortcut supply reasons to explore. No external character mesh, art production, companion system, engine migration, inventory or progression tree is assigned.

This assignment superseded the previous plan to wait for more build 49 feedback before selecting another gameplay change. The initial implementation assignment did not authorise merging the preview stack or uploading another build. The maintainer later explicitly requested TestFlight delivery; the [build 50 record](../history/prototype-plan-through-build-57.md#internal-testflight-build-50--available) verifies that internal preview. Main/the stack remain unmerged.

## Ownership

Keep one authoritative hero and action clock. Extend the shared layout with level identity, elevation, walkable areas, solid footprints and explicit connections. Reuse the existing swept circular collision on each storey; authored stair ramps interpolate height between levels. The first slice does not support arbitrary slopes, falling or fighting on stairs. Focus, damage, triggers and warnings must use the same level context; coincident horizontal positions on different floors cannot interact.

Separate environment presentation from fighter presentation. Pure visibility rules choose which building/floor/wall groups appear; RealityKit applies those decisions. Characters, lights and gameplay collision are not children of a fading roof group. Hiding a wall or floor is a rendering decision and cannot change movement or combat authority.

Add a shared sprint intent through the existing input resolver and interruption gates. Reuse the existing run clip, driven by actual resolved displacement. Normal travel keeps its resource rules; the faster sprint spends stamina, respects defensive/action priority and stops safely on interruption. Exact tuning remains a playtest candidate, not a settled game balance.

## Visibility and camera

Entering a building hides its overhead roof/slabs/storeys while retaining the occupied floor. A cellar also hides that building's covering ground slab, not the whole outdoor terrain. Selected foreground wall tops cut away while low bases retain spatial boundaries. Check only nearby tagged blockers with projection-correct rays; orthographic rays are parallel with distinct origins. Short transitions and delayed restoration avoid doorway flicker. Keep camera orientation fixed and follow resolved elevation smoothly.

Prefer opaque or fully hidden steady states. RealityKit's [OpacityComponent](https://developer.apple.com/documentation/realitykit/opacitycomponent) supports short visual fades; [Apple's asset guidance](https://developer.apple.com/documentation/usd/creating-usd-files-for-apple-devices) warns about transparency overdraw, and [Swift Splash](https://developer.apple.com/documentation/visionos/swift-splash#Specify-sort-ordering-for-transparent-entities) documents overlapping transparent-entity sorting. Native [clipping](https://developer.apple.com/documentation/realitykit/clippingcomponent) remains an option if sectioned visuals prove insufficient; no custom shader framework is required initially.

## Authoring and reuse

This revisits [ADR 0023](0023-basic-rig-dungeon-prototype.md)'s authoring gate. The small, disposable prototype continues to use one Swift value definition shared by rules and presentation, now with explicit building/level semantics. Do not maintain a second manually synchronised layout in Blender. Before producing environment art or authoring another building, map the existing Blender exporter to this proven contract and choose one source of truth. Preserve existing authoring files and historical checkpoints; do not restore the bridge runtime.

Keep one app/module and test target. No streaming, new runtime dependency, navmesh or generic world framework is needed for this bounded area. If area size later exposes measured loading or navigation limits, revisit those decisions with evidence.

## Verification and review

Run the full standard check and source-bound rendered routes covering sprint/stamina, outdoor/interior travel, all stair transitions, roof/wall restoration, combat and interruption/reset. Tests must reject cross-floor contacts/triggers and demonstrate that visibility changes leave collision intact. Retry and Restart retain their documented distinctions. Record actual camera/visibility state alongside route evidence.

Claude's review is requested in issue #263 and the prepared PR. A posted request is not a completed review. Resolve concrete findings, retain reasoned disagreements and read replies during implementation. Simulator correctness and recordings do not establish physical touch/controller comfort, sustained iPhone performance or enjoyment; those remain later milestone evidence. Use [RealityKit profiling](https://developer.apple.com/documentation/realitykit/improving-the-performance-of-a-realitykit-app) to find actual bottlenecks.
