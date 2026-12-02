# ADR 0034 — one-room lighting and shell-authoring comparison

**Date:** 1 December 2026. **Status:** implemented static comparison; production adoption proposed. **Decider:** maintainer after visual review. **Tracking:** [#337](https://github.com/RonildoBraga/lauder/issues/337). The [plan](../prototype-plan.md) owns current validation and delivery gates.

## Context

The maintainer did not accept the candle diagnostic's appearance and authorised a richer one-room comparison before choosing a production renderer. They also requested simpler connected building authoring and suggested a camera-to-player cone to see through obstructions. These assignments do not replace gameplay, retire sprites or authorise a release.

## Decision

Use a separate saved Blender room, actual door/window openings, a hearth and window spotlight, a table/pillar, and the existing neutral idle actor. Render a Cycles reference, then compare matched sprite and actual 3D actor controls in a Debug-only RealityKit fixture. Keep the orthographic orientation at 35° pitch / 45° yaw; use a labelled 9m vertical span for the small room. Normal gameplay framing remains unchanged.

Export one globally packed UV atlas of genuine Cycles **indirect diffuse reflected radiance**, including receiver colour. Add it once through PBR emission; native direct spotlights and their shadow maps remain active. Probe illumination is zero, and each render model explicitly selects a no-IBL source to suppress RealityView's default image light. The [physical follow-up](../reviews/room-lighting-phone.md) verifies why both controls are necessary. This simple additive approximation is not a native directional `LightmapResource`, diffuse-probe implementation or full path tracer. It excludes specular indirect response, moving actor GI and changing-wall/light rebakes. Actor controls receive live direct light only. Compare direct-only and shadow-disabled views to expose what each technique contributes.

Blender and native spotlight intensities have explicit separate calibration. Source material and light values are exported, not duplicated in Swift. The reference uses Blender's colour management while RealityKit uses its own tone mapper; pixel equality is not an acceptance criterion. The raw atlas remains scene-linear HDR, independent of display exposure.

The source room has three editable wire controls: footprint, door and window. An explicit Update shell operation generates connected floor, roof and wall chunks around openings. The pieces retain separate camera visibility; they remain complete for offline physical lighting. Rebuilding requires UV repacking, a deliberate source save and a new bake. Nothing rebuilds, saves or exports automatically. This demonstrates simpler authoring without changing the production house, its box schema, stairs or collision/visibility ownership. Any house migration must first prove unchanged export parity and scratch edit/revert controls.

## Camera cutaway assessment

For an orthographic camera, start with a depth-limited, camera-aligned oval corridor rather than an apex cone. It should reveal the actor and nearby accepted travel path, cut only marked obstructions between camera and actor, and leave geometry behind the actor intact. Use accepted movement, smoothing and hysteresis to avoid wall-pressure flicker. Floors, room membership, collision, enemy visibility and attacks retain their existing authority.

Outside a building, conceal its interior before applying a camera cutaway. Inside, reveal only the allowed current floor/room. A hole in the exterior shell must never expose disabled interior content. Thin walls need stable inner faces/caps to avoid hollow edges. These rules remain necessary even if the shader makes partial cuts possible.

A scratch native GPU proof found that ordinary fragment discard removes both the visible roof and its spotlight shadow. A projection-type guard preserved that shadow for an orthographic viewer and perspective spotlight shadow camera. It cannot distinguish the viewer from an orthographic directional-light shadow camera; it is therefore unsuitable as a general outdoor solution. The proof is not integrated into gameplay. Verify a robust camera/shadow separation method and exterior concealment before adopting a moving cutaway. Do not let a successful indoor shader test imply sun-shadow or mobile-performance acceptance.

## Options considered

| Option | Trade-off |
| --- | --- |
| Full real-time path tracing | Substantial renderer work and baseline-phone cost; not selected |
| Bake final beauty into Unlit images | Rich static appearance, but no live PBR direct/shadow response |
| PBR plus one indirect-radiance atlas | Small bounded comparison; scalar additive GI and no actor probes |
| Native directional lightmaps and diffuse probes | Useful later if this appearance is accepted; requires correct basis/UV/probe generation |
| One indivisible building mesh | Fewer objects, but loses needed selective visibility/ownership |
| Few authoring controls and generated sections | Selected room proof; easier editing with runtime separation preserved |

## Consequences and gates

Keep one app/module, existing input/rules and saved-source provenance. No dependencies or editor installation are required. The atlas adds 2 MiB of uncompressed linear data within the unchanged aggregate 112 MiB gate. It has a zero-bounce negative control, payload hashes, global UV checks and source/producer receipts. Source tests, Simulator output, native-Mac GPU output and sustained iPhone measurements establish different facts.

Before adoption: inspect the room's appearance and sprite/3D trade-off; prove visibility/shadow separation, exterior concealment and animated actors; measure phone memory/frame pacing; obtain Claude's independent review and maintainer direction. Keep existing unmerged candidates and delivered TestFlight control distinct. No merge or deployment follows from this record.

## Primary references

- [Apple's interior lighting demonstration](https://developer.apple.com/videos/play/wwdc2026/279/?time=120), [RealityKit global illumination](https://developer.apple.com/documentation/realitykit/scene-content-global-illumination), [LightmapResource](https://developer.apple.com/documentation/realitykit/lightmapresource), [DiffuseProbeResource](https://developer.apple.com/documentation/realitykit/diffuseproberesource).
- [Spotlight shadow light size](https://developer.apple.com/documentation/realitykit/spotlightcomponent/shadow/lightsize), [custom materials](https://developer.apple.com/documentation/realitykit/modifying-realitykit-rendering-using-custom-materials).
- [Blender Cycles baking](https://docs.blender.org/manual/en/latest/render/cycles/baking.html).
