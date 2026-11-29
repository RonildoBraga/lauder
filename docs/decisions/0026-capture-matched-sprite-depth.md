# ADR 0026 — capture-matched sprite depth and travel/defence samples

**Date:** 30 November 2026. **Status:** fresh capture, full checks and paused flat-storey depth/registration comparison pass; ordinary gameplay and review gates remain in progress.
**Tracking:** [#303](https://github.com/RonildoBraga/lauder/issues/303), with broader visual/physical gates in [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281).

## Context and authority

The maintainer tested sprite TestFlight **0.1.0 (55)** and instructed **“It worked. Can we fix the floor clipping and add the missing sprite animations for walking, guarding and dodging next?”** (project chat, 30 November 2026; no public permalink). This assigns a bounded correction using the existing mannequin, camera and engine. Positive gameplay feedback is not measured phone performance or exhaustive control evidence.

Build 55 is delivered from frozen source `2fb6d1a` in [PR #301](https://github.com/RonildoBraga/lauder/pull/301). Its [delivery record](https://github.com/RonildoBraga/lauder/blob/29bfbbe9ddec70181bc9a0aabd8f5a14234a02fe/docs/reviews/sprite-phone-preview.md) verifies Apple processing and unchanged tester access. That release worktree, archive and evidence remain intact. This record supersedes the pending-delivery/current-assignment wording inherited from [ADR 0025](0025-hybrid-sprite-experiment.md), without changing its historical proposals or failures. No new merge or upload is assigned here.

The [P2 evidence](../reviews/p2-sprite-presenter.md) shows why a flat upright card is insufficient: opaque feet/weapons intersect the floor in 200 of 208 poses. A large fixed offset would hide some clipping while misordering scenery or actors. The existing capture already resolves 21 small mannequin/equipment boxes, providing bounded geometry that can preserve depth without adding another renderer.

## Working decision

Keep the pre-rendered colour/alpha images. Build standard RealityKit presentation geometry from each captured pose's 17 mannequin proxies plus blade, crossguard, grip and shield. Project its UVs with the same fixed orthographic camera and source pivot used during capture. An unlit material preserves the baked appearance; ordinary mesh depth restores the demonstrated flat-storey/scenery ordering. This is capture-matched geometry, not a per-pixel depth texture, dynamic-lighting solution or new game engine. The [evidence report](../reviews/sprite-depth-and-motion.md) records actual registration/occlusion and effective negative controls; it does not claim arbitrary slope or terrain-aware foot acceptance.

Extend the existing sampler/recipe to six clips over eight headings: idle 1, run 12, slash 13, walk 12, held Guard 1 and Dodge 13 samples per heading: **416 frames**. Actions consume accepted phase progress; locomotion consumes displacement. Guard matches Stage's bracing, fixed shield centre and fitted arm sockets. The single held pose does not establish moving Guard composition; that case and unbaked backward/strafe/reaction/death states remain explicit diagnostics.

Retain fixed clip/heading rendering canvases, camera 35° pitch/45° yaw and common world scale. After rendering, crop only transparent margins for packing, retaining each source canvas/crop and deriving the packed pivot and landmarks by subtracting the crop origin. No resampling, pose fitting, recentering, reduced resolution or omitted samples may make the budget pass.

Use one fully transparent pixel inside each packed frame boundary, giving two between neighbouring opaque silhouettes with no mipmaps. Source padding remains 4 pixels and transparent RGB colour bleed remains 2. The first expanded attempt exceeded the budget and was not published. The successful third fresh capture/validation retains all 416 frames at unchanged scale in three pages, **33,395,968 bytes / 31.85 MiB**, below the unchanged **32 MiB logical RGBA** cap and within the 2048-pixel page limit. Opaque RGBA pixels and saved-source hashes are preserved. Encoded PNG size and logical bytes do not establish GPU residency or phone frame pacing.

## Ownership and alternatives

Blender's saved rig/Actions and checked pose export remain source assets. The Swift sampler compiles against current pose/rule helpers; semantic Stage tests reject meaningful assembly drift without invalidating images for unrelated comments. Python owns deterministic capture orchestration, crops/packing and bounded metadata/pixel validation. The canonical app content folder owns only generated pages/manifest. Source geometry in the manifest is presentation data and cannot become an independent collision, movement, contact or timing authority.

Keep Swift/RealityKit, one world, one rule clock, current floor/cutaway rules and shared input/lifecycle handling. Do not change colliders, disable depth, introduce a large camera bias, custom shader framework, SpriteKit layer, dependency or production artwork. A relit full-3D character remains the Debug comparison. Normal/depth texture passes or a generic rendering abstraction would need a separate demonstrated need and assignment.

Claude's independent [alternative in #304](https://github.com/RonildoBraga/lauder/issues/304) recommends simpler folded-card geometry and approximately 0.63 stops of brightening. His numeric projection result is not a built/rendered test; the proposal explicitly places some elevated weapon pixels at floor depth and identifies ramp/opening approximations. The implementation response retains the captured boxes for weapon/elevation depth and defers colour calibration from this assigned depth/animation correction. This is a reasoned design choice to validate, not proof that folded geometry is universally unsuitable or that colour already matches. A future representative asset may justify a smaller depth proxy after actual occlusion/contact comparisons.

The candidate adds per-frame geometry and keeps baked lighting/directional limitations. Cached geometry and shared page textures avoid per-tick asset rebuilding, but do not prove lower CPU/GPU cost. The 21-box construction is deliberately bounded to this mannequin/equipment assembly; it does not establish a general solution for future skinned characters, cloth or arbitrary mesh topology. Seams, alpha edges, hidden surfaces, pose transitions, moving Guard and weapon/contact context need actual rendered inspection; valid metadata alone cannot settle them.

## Acceptance gates

- [x] Fresh source-frozen capture with 416 frames, exact pixel-input provenance and unchanged authoring files; actual decoded alpha/crops, pivots, projected landmarks, 21-box geometry and fixed budget pass.
- [x] Actual Stage parity and meaningful negative/mutation controls for geometry, Guard assembly, phases, crop/scale/pivot and page/resource integrity; complete standard checks pass on `af2be21`.
- [x] Actual selected-pose raster registration and front/behind depth on flat ground/upstairs/cellar: 750 captures / 150 fixtures, all 146 positives within fixed 2-pixel tolerance and all four negatives effective, including original flat-card depth failure. These are not arbitrary ramp fixtures.
- [ ] Complete ordinary sprite gameplay for walk/sprint, held Guard, Dodge, combat/contact, stairs, Pause/recovery and Retry; verify real Release startup/diagnostic exclusions separately from a successful Release build. No terrain-aware foot/slope adaptation is assigned or claimed. Unsupported compositions remain labelled.
- [ ] Claude independently reviews the prepared implementation/evidence, actual findings are answered and CI passes. Posting a request does not establish a review.

The [prototype plan](../prototype-plan.md#sprite-depth-and-motion-follow-up--in-progress) and evidence report bind the passed capture, full-check and paused-comparison results to clean source `af2be21`. Later source `2721620` only excludes a Debug orientation diagnostic from the Release path, with a separate successful Release build. Final ordinary routes, actual Release startup and CI/review remain separately tracked. Colour matching, phone controls/readability, loaded residency and sustained performance remain separate from these implementation checks. No new delivery or full visual adoption follows automatically.
