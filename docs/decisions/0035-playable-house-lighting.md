# ADR 0035 — playable sunset and candle house preview

**Date:** 1 December 2026. **Status:** assigned preview; permanent renderer adoption remains a review gate. **Tracking:** [#339](https://github.com/RonildoBraga/lauder/issues/339). The [plan](../prototype-plan.md) owns validation and delivery status.

**Later decision:** [ADR 0037](0037-native-house-rendering.md) adopts the native sunset/candle renderer for normal Release; sprite/room/candle comparisons remain Debug-only. Original checkpoint results below retain their original source and scope.

## Context and scope

After accepting the corrected dark room appearance, the maintainer requested the full house with sunset outside, candlelight inside and a walkable phone preview. Preserve the current gameplay, architecture, aligned levels, stairs and cutaway/interior-concealment policies. This assignment authorises a signed cable preview, not merge, TestFlight or retirement of sprites.

## Decision

Use the existing native 3D house and animated mannequin rigs in a Debug-only `--house-lighting` path. The existing coloured actor/house sprite images contain their own sunset shading; they cannot provide this candle-lit result without new neutral production images. Keep those paths available as comparisons.

The subsequent TestFlight assignment extends this same native core to a Release preview through `LAUDER_HOUSE_LIGHTING_PREVIEW`. Ordinary Release gameplay opens the candlelit house with the fixed camera/exposure; Debug diagnostic defaults, static comparisons and capture/playtest runners remain excluded. The delivery branch retains sprite comparisons and does not establish permanent renderer adoption or authorise merging the parent stack.

The canonical saved house remains the sole editable geometry source. A small saved lighting rig links that house and owns six calibrated spots, two per floor. Export source-bound, face-separated receiver meshes beneath the original runtime owners; their transforms, visibility and collision authority remain unchanged. Split exterior and floor receiver layers so each surface and actor receives the appropriate light. Every actor resolves its own interior/floor membership, including both ends of an active stair. Exterior actors use sunset; indoor actors use their floor's candles.

Reuse the room comparison's bounded linear-HDR upload and Cycles helpers. Bake only candle indirect diffuse reflected radiance into one 512² RGBA16F atlas. The bake includes physical roofs, walls and floors, excludes dynamic geometry, and disables SUNs and world illumination. PBR adds this reflected colour once through emission; live spots provide direct lighting and shadows. Animated actors receive direct light only. There is no runtime ray tracing, actor GI or rebaking when a door opens. Disable probe contribution and explicitly bind each render model to a no-IBL source to suppress RealityView's separate default image light.

## Cutaways and physical shadows

Maintain a single combined static shadow mesh under an independent, enabled world-space parent. Reverse each triangle's winding away from the fixed orthographic camera and back-cull it in the camera pass. Lights explicitly use double-sided shadow culling and include its separate caster layer. Thus camera cutaways can hide presentation pieces without opening a physical hole in the light-blocking house. The shadow mesh has no camera colour/depth contribution; this requires the existing fixed 35°/45° orthographic orientation and an unrotated parent. Do not generalise it to a perspective or orbiting camera.

Keep direct candles shadowed whenever active. Activate relevant visible actor floors, including connected stair floors, rather than retaining unshadowed direct sources behind walls. SUNs use fixed shadow coverage because the tested native renderer's automatic projection did not produce the expected shadow. Actual component storage, rather than convenience getters that synthesise defaults, supplies telemetry.

This preview retains existing cutaway caps and room concealment. It does not introduce a cone shader or reveal hidden interiors. Opening a movable shortcut does not rebake indirect illumination; the static shadow proxy excludes that dynamic door. These approximations need visual review rather than claims of physically exact lighting.

## Boundaries and validation

The atlas adds 2 MiB. All retained image families and both comparison maps remain within the unchanged 112 MiB logical base-texture gate; this is not measured GPU residency. No new dependency, app module, world definition or collider is introduced.

Validate source/input/output hashes, complete owner coverage, geometry/UVs, a black zero-bounce bake, real shadow-component state, no-IBL bindings and per-actor layers. Run normal gameplay routes with lighting enabled, frozen positive/negative image controls, and physical A15 checks. Simulator results and native Mac GPU proofs do not establish iPhone shadow support, controls or sustained performance. See the [report](../reviews/playable-house-lighting.md) for actual results and limitations. Request Claude's independent review through GitHub before proposing adoption.
