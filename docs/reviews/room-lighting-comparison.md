# Room lighting, shell controls and camera-cutaway assessment

**1 December 2026 · Codex implementer · [#337](https://github.com/RonildoBraga/lauder/issues/337).** This initial static comparison did not include a phone delivery or adopt a production renderer. The later [physical iPhone follow-up](room-lighting-phone.md) records authorised cable previews, identifies default image lighting as the bright-result cause and verifies the correction. The [plan](../prototype-plan.md) owns current review/delivery gates; [ADR 0034](../decisions/0034-room-lighting-comparison.md) explains the design. The original candle diagnostic's failed/inconclusive controls remain unchanged.

## Source and visual target

The new saved `blender/lighting/room-comparison/room.blend` has a 6 × 5m interior, real door/window openings, a hearth, table, rug, pillar and the existing neutral idle pose. It contains 30 static meshes / 360 triangles and 21 reference actor boxes. Complete roof/wall geometry remains in the physical Cycles source; camera-hidden upper front sections/roof expose the room for this fixed reference.

Final source SHA-256: `9a323011ebadf9dce22719700feb60cfa6bab86e5d3120026901a3b330518bad`. The renderer/baker open it in separate background processes and do not save it. The artist's existing open house document was not changed or discarded.

![Saved Blender Cycles reference](room-lighting-comparison/blender-reference.png)

The native fixture uses the same exported evaluated geometry, flat PBR material values, two authored spotlights and actor position/heading. It retains the 35° pitch / 45° yaw orientation with a tighter, labelled 9m vertical span. The source's Blender exposure is 1; its explicit native camera exposure is 2. Authored native light intensities are 30,000 / 15,000, separately calibrated from Blender's 600 / 300 watts. These values are not a general unit conversion. Blender AgX and RealityKit tone mapping differ; this is an appearance comparison, not pixel equality.

## Genuine indirect-light control

Cycles bakes indirect diffuse reflected radiance with receiver colour included, direct light disabled, four diffuse/eight maximum bounces, **512 fixed samples** and adaptive sampling disabled. A second bake with zero diffuse/maximum bounces must be black. Actors are excluded so their shadows are not permanently painted into the room. One globally packed UV atlas serves every static mesh.

The 512² linear RGBA16F map is added once through native PBR emission beside live direct spotlights and soft shadow maps. The initial fixture requests zero environment-probe weight. The later [phone follow-up](room-lighting-phone.md) identifies RealityView's separate default IBL and explicitly disables it; the initial weight setting alone did not exclude every ambient contribution. This is a scalar reflected-radiance approximation, not a native directional lightmap/probe implementation, final beauty texture or full real-time ray tracing. Dynamic actors have no indirect probes. The [receipt](https://github.com/RonildoBraga/lauder/blob/4f6c47b9c30e1e2cf18cb751ba368c725a89a49c/blender/lighting/room-comparison/manifest.json) records actual settings, source/tools/inputs, output hashes and positive/negative statistics. The final positive map has 98,920 nonblack pixels and maximum linear value 0.1064453125; the zero-bounce control is exactly black. Portable verification rejects changed source/producer data, invalid geometry, overlapping UVs, unsafe/nonfinite half pixels and incorrect calibration.

Early 64/adaptive-512 trials were too noisy, and the initial native calibration was too dark. They were retained privately as failed controls. Fixed sampling and explicit source-owned calibration improve the comparison; this does not establish final art quality or acceptable phone performance.

The additional map is exactly 2,097,152 bytes. Combined declared base texture allocation is 115,316,992 bytes (109.975 MiB), within the unchanged 112 MiB gate. This budget is not a measurement of total app RAM or sustained GPU cost.

## Native and Simulator observations

The native macOS RealityRenderer scratch adapter uses the same fixture/export and neutral atlas on an Apple M3 Max, with an sRGB readback target. The [binding record](room-lighting-comparison/binding.json) connects the certified source/export bytes and retained captures. UIKit colours are adapted to AppKit; it is not a new product platform. Matched `mesh`, `sprite`, `-direct` and `-no-shadows` controls distinguish baked bounce, live shadows and actor representation. The [capture metadata](room-lighting-comparison/native/mesh.json) confirms canonical exposure 2, native light values 30,000 / 15,000 and no scratch intensity multiplier. [Paired controls](room-lighting-comparison/native/controls.json) record 214,415 changed pixels for indirect-on versus direct-only, and 58,126 for shadow-on versus shadow-off (channel difference greater than one). These are response controls, not a quality or performance pass.

![Native 3D actor, direct light plus baked indirect colour](room-lighting-comparison/native/mesh.png)

![Native neutral sprite actor under the same room lights](room-lighting-comparison/native/sprite.png)

The Simulator run captured all six views with token-bound readiness, fixed rule clock zero, two calibrated spots, 22 visible room meshes and the correct HDR hash. Its top-75%-of-frame controls exclude the caption: GI changes 519,105 pixels and shadow toggling changes 86,982 (channel difference greater than one). The final mesh/sprite captures explicitly label Simulator as a lighting diagnostic. The result is substantially brighter/flatter than native output; `supportsApple6: false` is recorded, but does not establish the cause or a blanket shadow API requirement. Do not infer absence of shadows from appearance alone, or treat this as phone visual acceptance.

Public Simulator metadata omits ephemeral readiness UUIDs, which only correlate a capture with its launch and provide no authentication. Raw private readiness reports are preserved. GitGuardian's two generic-entropy findings referred to those UUID fields, not credentials.

![Simulator diagnostic, not a native lighting quality benchmark](room-lighting-comparison/simulator/mesh.png)

The real 3D actor casts a clear long floor shadow. The existing one-view depth sprite loses/distorts that shadow under the same light. Explicitly enabling `DynamicLightShadowComponent(castsShadow: true)` did not fix it: default and forced sprite image hashes were identical in the scratch control. Do not claim that neutral pixels and depth normals provide complete 3D lighting/shadows. No shadow workaround, fake actor ambient fill or full neutral animation conversion was added.

Static results do not cover moving actors, actor GI, indoor/outdoor transitions, arbitrary moving doors/walls, floor-isolated production lighting, damage flashes or iPhone memory/frame pacing. Camera-hidden native meshes are disabled, so they do not cast live direct shadows. Their complete geometry still blocks the offline bake. That difference remains a production-adoption blocker.

## Simpler shell authoring

Three editable wire controls replace manual assembly of wall connections in this room: footprint/height/thickness, door and window. An explicit Update operation generates connected box sections, floor and roof. Runtime chunks stay independent for selective camera visibility. Source signatures reject controls or generated geometry edited without an update, and reject a changed helper. UV packing/camera display changes are permitted.

Nine shell-authoring headless Blender tests pass, including saved-file reload, independent wall/opening coverage, deterministic resizing/rebuild, invalid edit preservation, unrelated authored-object protection and stale control/mesh/camera/helper rejection. The independent coverage oracle samples 336 points. Five additional fresh-factory Blender exporter tests check triangle winding/normals, reflected/inherited transforms, applied-mirror recovery and singular rejection. Six portable export tests cover payload/calibration/stale actor-reference contracts. Mirrored or singular world transforms require correction before baking; the saved actor-reference atlas fingerprint must match its current input. Ordinary checks do not require Blender; the guide separately documents the headless tests.

The production house is unchanged by this authoring proof. Migrating it requires unchanged export parity, stable visual/collision/section owners, stair holes/endpoints and floor presets. The smallest follow-up is a cellar-only in-place control pilot; ground doorways, upper stair holes and site floors make whole-house conversion a larger task. A single indivisible mesh would make visibility and collision ownership harder rather than automatically simplifying them.

## Camera-to-player cone / oval proof

The maintainer proposed looking through obstructions within a cone. Because this camera is orthographic, the recommended first shape is a depth-limited camera-aligned oval corridor. It should cut eligible obstruction surfaces before the player and a small accepted-movement lookahead. It should preserve structures behind the player, floor identity, collision and enemies' own visibility. Smooth accepted movement with hysteresis; do not expand from blocked joystick pressure.

When outside, conceal interior content independently before cutting the exterior. When inside, only the allowed floor/room can be revealed. The shader alone cannot infer that authority. Cap cut edges / retain thickness so navigation still has depth cues.

A separate native GPU proof used an opaque plate, white receiver, one shadowed spotlight and circular world-XZ fragment discard. It is a material/shadow diagnostic, not a moving cone or a completed house visibility implementation.

| Control | Plate view | Centre receiver RGBA |
| --- | --- | --- |
| Opaque | Complete plate and complete shadow | 0, 0, 0, 255 |
| Ordinary circular discard | Hole in plate **and shadow** | 104, 104, 104, 255 |
| Removed plate | No plate shadow | 104, 104, 104, 255 |
| Projection-guarded discard | Visible hole, intact spotlight shadow | 0, 0, 0, 255 |

![Ordinary discard also removes the lighting blocker](room-lighting-comparison/cutaway-naive-shadow.png)

![Bounded indoor proof preserving the spotlight shadow](room-lighting-comparison/cutaway-indoor-shadow.png)

The guarded shader applies discard only when `uniforms.view_to_projection()[3][3] > 0.5`, distinguishing the orthographic viewer from this perspective spotlight shadow camera. A directional-light shadow camera can also be orthographic, so this distinction is not robust outdoors. The proof used runtime Metal compilation after expanding installed SDK headers privately; it did not install the missing offline Metal Toolchain or add an app shader/build workflow. No SDK header copy or shader workaround is shipped.

The current result supports further bounded cutaway investigation, not a global replacement. Before implementation, prove robust camera/shadow separation, exterior concealment, floor/doorway behaviour, cap edges and baseline-phone cost. Keep existing selective visibility policy as the authority.

## Validation and next gate

The final `./scripts/check` passed after all review fixes: portable source/resource/provenance checks, strict Swift formatting, the app build and hosted Swift Testing on iPhone 17 Simulator. Six portable export tests, 29 resource-contract tests, nine shell and five exporter headless Blender tests pass. Six rendered Simulator controls plus two final labelled captures and six native GPU controls are retained above. Independent code review findings for HUD observation, reflected transforms and stale reference inputs were addressed. Changed-document relative links and capture bindings pass. Claude's independent review is requested through #337 and the prepared draft PR. No review is implied by posting a request. The maintainer must review appearance before production adoption; merge, phone installation and TestFlight upload remain unassigned.
