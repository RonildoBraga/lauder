# ADR 0033 — bounded candle-lighting comparison and aligned house floors

**Date:** 1 December 2026. **Status:** implemented comparison; two basic physical pairs verified, full lighting acceptance pending effective positive controls and review. **Tracking:** [#335](https://github.com/RonildoBraga/lauder/issues/335), following [#333](https://github.com/RonildoBraga/lauder/issues/333). The [plan](../prototype-plan.md) owns verification and review gates. The later static phone check is authorised; no merge or TestFlight upload is assigned.

## Context

The maintainer clarified that sunset belongs outdoors and the house is candlelit, then authorised the proposed one-room lighting pilot. The same assignment requests equal cellar, ground and upper footprints with vertically aligned exterior walls. The existing ground interior is 20 × 9 metres; the smaller cellar and upper footprints do not meet that requirement.

The current images contain baked sunset shading and use Unlit materials. Native candles cannot relight them. At the preceding global-sunset checkpoint, duplicating complete indoor/outdoor actor atlases would raise image allocation from about 103.60 MiB to 194.05 MiB before additional environment images, beyond the unchanged 112 MiB limit. Replacing the entire presenter before testing a smaller alternative would unnecessarily disturb its animation, alpha and depth checks.

## Decision

### Authored house

Edit the saved Blender objects and linked semantic markers, retaining the ground footprint, doors and stair endpoints. Expand cellar and upper floors to the ground's 20 × 9 metre interior, align the exterior wall planes and retain the stair holes. Expand the upper roof and retire the two lower roofs that become obsolete. Keep the four floor-inspection View Layers and existing collision/visibility ownership. These are content invariants for this house, not restrictions on every future building.

### Lighting comparison

Build a separate, labelled Debug fixture with one actual authored room, its exterior doorway, two candle sources, a hero and a guard. Keep normal gameplay and the current rendering control available. The fixture is a lighting proof, not a new gameplay mode or production relighting acceptance.

Blender remains the source. A linked room marker and explicitly tagged POINT lights supply checked pilot bounds, candle positions, colours, power and radius. The doorway references the normal level data. Export one small pilot resource from the same saved source; do not author another coordinate layout in Swift. Keep the existing world schema and sunset control contract unchanged.

Capture eight neutral idle headings for each actor with the existing sampler, proxy meshes and fixed camera. Pack the 16 frames into one bounded atlas, retaining actual frame boxes, crops and pivots. This limited extra resource must fit both its own 4 MiB limit and the existing aggregate 112 MiB gate. Do not duplicate full animation families or add a normal-map atlas.

Render these images with lit materials on the existing capture-matched depth surfaces and normals. Use iOS 27 [render-light layers](https://developer.apple.com/documentation/realitykit/renderlayercomponent) to restrict the exterior sun/fill and the room's candles. Apply ownership to actual render entities; actor lighting follows each actor's position independently. Native lamp intensity uses explicit empirical calibration, not an assertion that Blender watts equal native lumens.

The room itself initially uses source-derived native 3D surfaces as a labelled lighting control. Interior and exterior faces of shared wall boxes require separate render ownership, while their authored geometry, collision and cutaway parents remain intact. This does not claim that the existing house sprite images have been relit.

Camera cutaways must not change lighting ownership. Render-layer membership is discrete and does not supply a smooth doorway crossfade. Test the boundary and any scripted fixed-pose movement honestly before selecting a production transition technique. Door/window daylight spill, animated neutral clips and a production environment-lighting format remain later decisions.

## Alternatives and consequences

| Option | Assessment |
| --- | --- |
| Add candles to current Unlit sprites | Insufficient: the baked sun direction remains in their pixels |
| Duplicate every sprite family for indoor lighting | Rejected for this pilot: excessive image memory and repeated animation content |
| Replace all production materials/captures immediately | Deferred until the bounded fixture demonstrates appearance, depth and cost |
| Neutral idle sprites on existing normals, with room-scoped lights | Selected for comparison: small image payload and limited presenter changes |
| New normal atlases, custom lighting shaders or general streaming framework | Defer until this pilot demonstrates a concrete need |

The fixture must cover actor independence across the doorway, candle falloff, sun exclusion indoors, room/floor isolation, covered/open roof comparison and white hit flashes. Actual captures must establish renderer behaviour; reading layer metadata alone is insufficient. Paired controls preserve marker geometry, use opaque sprite-alpha masks and include deliberately unfiltered candle controls to establish response at the same position. Partial comparisons cannot report acceptance. Simulator timing is not sustained iPhone performance evidence.

The tested Simulator GPU reports no Apple6 support, which Apple's light-filtering APIs require. It visibly fails indoor sun exclusion; the fixture and runner identify this as an unsupported diagnostic rather than passing or silently selecting a new renderer. A private Mac Catalyst diagnostic on a supported GPU gives limited qualitative evidence, not a product-platform change or complete numeric/mobile acceptance. The [source-bound report](../reviews/candle-lighting-pilot.md) records the results. Normal gameplay retains its baked controls while the supported-target gate remains open.

The later [physical iPhone follow-up](../reviews/candle-lighting-phone.md) passes the fixed-pose indoor sun-exclusion and candle-response pairs on A15 hardware. The extended exterior/upper positive controls remain ineffective, so zero change in their negative pairs does not establish isolation. The maintainer did not accept the appearance and requested a review of the lighting approach before further implementation. If this pilot is continued, fix its bounded probes and inspect placement, falloff/power, visible-face normals and renderer response before attributing the result or extending the technique. No full renderer adoption, animated gameplay or sustained phone performance follows from this static result.

## Verification and next gate

1. Prove aligned saved-source footprints, shell planes and retained stair openings after reload/export; keep arbitrary saved-object edit controls valid.
2. Validate pilot source links, finite light values, source/capture provenance, exact packaging and aggregate memory without requiring Blender for ordinary checks.
3. Build/test the native loaders and light/material ownership, then inspect paired rendered views that differ only in sun/candle enablement.
4. Repeat representative ordinary routes on the resized house and inspect Blender floor views.
5. Ask Claude to challenge both content and lighting boundaries. Decide the next production step from the comparison rather than treating the existence of this pilot as acceptance.

This extends [ADR 0032](0032-shared-sunset-lighting.md)'s source authority while addressing its overly broad global-light assumption. Earlier source-bound reports and delivered TestFlight build 59 remain unchanged.
