# ADR 0037 — native house rendering for normal releases

**Date:** 2 December 2026. **Status:** maintainer decision; implementation/review in progress. **Tracking:** [#348](https://github.com/RonildoBraga/lauder/issues/348).

## Decision

Asked which renderer normal releases should use, the maintainer chose **“Use build 60’s native sunset/candle view”**. Use the existing native house surfaces, basic animated rigs, exterior sunset, indoor candles and baked static indirect light as the normal Release presentation. Remove the temporary preview compilation flag and the unreachable Release sprite-startup branch. Gameplay, camera, collisions, elevation and cutaway ownership remain unchanged.

Keep the sprite, candle and room comparisons as explicit Debug development tools. Preserve their saved sources, provenance, tests and historical evidence; this decision does not authorise deleting authored material. Their atlas pages, manifests and diagnostic maps must not join the Release app. Normal checks still validate these retained sources and run Debug tests, then exercise optimized Release startup and actual Bundle contents. The TestFlight workflow uses that same check before archiving.

## Consequences

This supersedes ADR 0030’s original default-candidate status and ADR 0035’s temporary Release-preview restriction. Their source-bound capture measurements and limitations remain historical evidence. Blender stays the world/animation source; Swift/RealityKit retains runtime rules and native presentation.

Static candle bounce remains baked, and dynamic actors do not gain runtime ray tracing or baked GI. Readability, shadow cost and supported-device performance findings remain tracked in [#345](https://github.com/RonildoBraga/lauder/issues/345) and [#346](https://github.com/RonildoBraga/lauder/issues/346). Rendering adoption does not claim those issues resolved, authorise merging the stack or deliver a new phone build. The [current plan](../prototype-plan.md) owns validation and remaining gates.
