# ADR 0038 — baked sprites as the single presentation

**Date:** 2 December 2026. **Status:** accepted direction; implementation and validation tracked in [#355](https://github.com/RonildoBraga/lauder/issues/355).

## Context and decision

The maintainer chose to return to the sprite-based hybrid and subsequently said [“No need to keep the native … Proceed”](https://github.com/RonildoBraga/lauder/issues/355#issuecomment-7342293142). This supersedes ADR 0037's native house renderer and its requirement to retain comparison renderers. Cleanup does not wait for a native-versus-sprite phone comparison. Git history preserves the reviewed native source at `fe92800895f0b20a91addb6d6afd0f616c75c44b`.

Use one production presentation in Debug and Release: pre-rendered hero, shared sentry and modular house images on capture-matched depth geometry. Keep Swift 6, RealityKit, SwiftUI, Swift Testing and the existing single app/test target. No renderer-selection framework, additional engine or runtime dependency is needed.

Blender remains the editable source for the house, its aligned floors and stairs, animation rig/Actions and lighting. Exported layout data remains authoritative for runtime geometry; image captures must not become a second editable level. Bake sunset outside and candlelight inside from the checked sources. Capture static house parts in their world placements with physical occluders present, excluding actors and movable doors/gates from baked contributions. Camera cutaways do not remove physical lighting occlusion.

## Runtime boundaries

- Plain Swift rules own movement, elevation, navigation, combat, progression and input legality. This change does not alter them.
- Existing section and interior-membership rules own visibility. Keep independent wall, floor, roof, doorway and cap ownership; being outside must not reveal an interior.
- Shared sprite resources own images and cached depth meshes. Per-instance presentation selects frames, transforms and hit feedback. Continuous movement is independent of eight-direction visual selection and sampled animation poses.
- A small baked light-field sampler supplies approximate actor colour modulation. It is not live physical relighting. Floor/stair membership, wall boundaries and a readability minimum must be respected.
- Ordinary terrain and gameplay cues may retain simple 3D geometry and the existing shadowless outdoor light pair. This is not a second house/actor renderer. Production sprites use unlit materials and do not receive those lights.
- Keep generated data, image packing and validation outside the app's gameplay rules. Both sentries share one appearance family; never duplicate complete atlases per actor or room.

## Shadows and limits

Unlit images do not automatically receive dynamic light shadows. An occlusion-material overlay failed the empty-caster floor control. Initial grounding controls had no positive result; later near-contact controls show a thin shadow on a lit floor but none on the tested unlit floor, in Simulator and on the baseline iPhone. Further Simulator material controls establish no compatible production method. These results establish neither production sprite reception nor hardware-wide API support or absence. The [follow-up](../reviews/sprite-only-migration.md#near-contact-shadow-follow-up) and [phone report](../reviews/sprite-phone-validation.md) record the distinction.

Validate a bounded actor contact/shadow presenter separately. Do not silently replace cast shadows with a decal, reintroduce the retired native renderer, or claim directional sun/candle shadows or physical-device support without evidence. The shadow investigation does not require preserving a native fallback.

## Production contract and consequences

The camera stays orthographic at 35° downward pitch and 45° yaw. Preserve world scale, frame pivots, animation phases, alpha cutout and capture-matched depth. Images never supply collision or action timing. Fixed-camera images do not support arbitrary camera orbit.

Retain the existing per-family limits (hero 32 MiB, shared sentry 64 MiB, house 32 MiB) and 112 MiB combined logical RGBA ceiling. Packing and exact image deduplication may share pixels while keeping each frame/instance's pose, depth and visibility metadata. Do not omit states, rescale images or enlarge a failed budget silently. Runtime compression cannot change logical source-byte accounting. Measure actual process/GPU residency separately.

The linked house-lighting source supplies production bakes; native surface uploads, live candle rendering, workshop/room/candle comparisons and their selectors are retired when their consumers are replaced. Preserve concrete export, pixel/depth, gameplay, lifecycle and resource-isolation checks, rather than dead experiments solely to retain their tests. Replace obsolete decision instructions with concise supersession links; keep useful source-bound evidence explicitly historical.

This choice establishes an aesthetic and ownership model, not an energy saving. Run the standard checks, actual Release resource/startup tests and rendered routes. Physical-device appearance, controls, supported shadow behaviour and sustained frame/GPU/memory/thermal measurements remain separate evidence. A new upload or merge still needs its applicable authorisation.
