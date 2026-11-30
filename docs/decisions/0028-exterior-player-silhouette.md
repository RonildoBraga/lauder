# 0028 — Closed exteriors and an occluded-player silhouette

**Date:** 30 November 2026. **Status:** maintainer requirement accepted; implementation and visual acceptance in review under [#318](https://github.com/RonildoBraga/lauder/issues/318).

The maintainer confirms preview 58.2's held wall-pressure fix, then asks to see the outside player behind architecture without seeing the house interior. This supersedes the outdoor architecture-removal behaviour in [0024](0024-outdoor-house-prototype.md). It does not change indoor cutaways, collision, controls or the asset pipeline.

## Ownership

`EnvironmentPresentation` keeps the roof, upper storey and walls opaque outside. A fixed body envelope reports only whether architecture hides the hero, with a larger release envelope to avoid edge toggles. Its far sides fit inside the collision circle so visible-side wall contact stays clear. The parallel-ray blocker/body test uses their Minkowski difference; animated equipment never drives this gate. This signal never removes geometry or reveals another actor. Leaving the existing doorway hysteresis region restores opaque architecture immediately; indoor cutaway fades remain.

`HeroOcclusionCue` owns one camera-facing quad and three cached materials sharing the already-loaded hero atlas. `SpritePilot.boundFrame` identifies the actual binding, including diagnostic stale-frame controls. The cue copies its UV transform and derives its scale/pivot from the same frame, using the fixed capture camera basis. It has no animation clock, collision, shadow or gameplay authority.

When the hero is occluded outside, one temporary model-sort group draws the opaque world, then the opaque, alpha-clipped, depth-independent tinted cue, then the ordinary depth-tested hero. Visible hero pixels overpaint the cue; obstructed pixels retain its tint. The group refreshes after new enemy/warning models are created, and sorting is restored when the cue turns off, especially before indoor translucent stair support is rendered. This follows Apple's [model sorting](https://developer.apple.com/documentation/realitykit/modelsortgroupcomponent) and [depth-reading](https://developer.apple.com/documentation/realitykit/unlitmaterial/readsdepth) APIs; rendered comparison is still required to validate the composition.

The cue disables [dynamic shadows](https://developer.apple.com/documentation/realitykit/dynamiclightshadowcomponent) and grounding shadows. No additional image, texture resource, 416-frame mesh set, custom shader or renderer is introduced. The existing white hit-flash card remains a separate primary-rendering role; primary-card diagnostics continue to count only that presenter.

## Limits and verification

The silhouette belongs to the current sprite presenter used by Release. The retained Debug 3D control verifies closed architecture and the occlusion signal, not a 3D-model silhouette. Indoor enemies receive no outside cue. Reference/fault calibration passes opt out unless the labelled house comparison explicitly requests it.

Native tests cover closure, immediate exit restoration, projected registration, texture/mesh sharing, bound-frame changes, reset and hidden/missing controls. `outdoor-occlusion` follows six real outside checkpoints with per-frame opacity and cue-state assertions. Paired `-no-cue` house views distinguish an added player silhouette from changed architecture. Include full and partial occlusion in actual pixel comparisons; flags and component presence alone do not prove rendered visibility. Phone acceptance and sustained performance remain separate from Simulator evidence.
