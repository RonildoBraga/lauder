# Room lighting — physical iPhone preview and default-light correction

**Codex — implementer · 1 December 2026 · [#337](https://github.com/RonildoBraga/lauder/issues/337) / [PR #338](https://github.com/RonildoBraga/lauder/pull/338).** The maintainer authorised a phone preview, then clarified that the expected result is the darker room reference, with warm local illumination and dark corners. This follows the [initial comparison](room-lighting-comparison.md); it records actual phone evidence, not a full-house lighting adoption.

## Installed source and scope

Signed Debug **0.1.0 (59.339)**, source `7295c1fa0a21641d0a2d1a908c7f133d155f3e60`, is installed by cable and left open on the baseline iPhone 13 Pro Max, iOS 27.2.1. The actual in-app GPU is Apple A15 GPU with Apple6 support. Readiness reports a frozen rule clock of zero, orthographic 35°/45° camera, 9m vertical span, native exposure 2, and the authored 30,000 / 15,000 spot intensities. Captures are unscaled 2778 × 1284 PNGs.

This is a still room with movement disabled. The displayed control uses real room geometry and matching 3D mannequin boxes; the neutral sprite variant was captured separately. It does not convert normal gameplay, all house floors or full character animations to this lighting path. The existing TestFlight build remains unchanged.

The signed app's bundle/version, code signature, team/device provisioning and packaged JSON/HDR hashes were verified before installation. The [binding record](room-lighting-phone/binding.json) records public evidence without signing material, device identifiers or ephemeral readiness tokens. Raw reports remain private.

## What caused the bright result

The first phone preview, **59.338** / `0c4345e`, looked bright and flat, like the earlier Simulator captures. Its A15 capability result rules out attributing that difference solely to an unsupported Simulator GPU. It had root environment-probe weight zero but no explicit image-based-light receiver binding.

RealityKit provides a default image-based light when an entity has no explicit receiver. That is separate from the virtual environment-probe contribution controlled by `EnvironmentLightingConfigurationComponent`. See [Apple's default IBL explanation](https://developer.apple.com/documentation/realitykit/portalcomponent) and [probe-weight configuration](https://developer.apple.com/documentation/realitykit/environmentlightingconfigurationcomponent). Setting probe weight zero did not disable that default image light in this app.

The correction adds one `ImageBasedLightComponent(source: .none)` entity and binds every room/actor render model to it. Root probe weight remains zero. Thus the comparison receives its authored direct spotlights and checked offline bounce map, without the additional default IBL. No gain, exposure, material, light intensity or baked-pixel change was used to darken the corrected result.

The fixed phone metadata verifies **51/51** model receiver bindings for the 3D control and **31/31** for the sprite control, source `none`, probe weight zero and no model-local probe overrides. The JSON and 2 MiB linear indirect map retain the same hashes as the initial comparison. The corrected phone image restores the dark corners, warm hearth pool and deeper shadow contrast of the requested target. Maintainer visual acceptance remains separate from that observation.

![Before: additional default image lighting washes out the phone room](room-lighting-phone/before-default-ibl.png)

![Corrected physical iPhone: authored lights and baked bounce, no default IBL](room-lighting-phone/mesh.png)

![Corrected physical iPhone: neutral sprite control under the same lighting](room-lighting-phone/sprite.png)

## Shadow control and verification

The follow-up also fixes shadow telemetry and makes removal explicit. `HasSpotLight.shadow` may return default settings even when no shadow component is stored. Earlier `shadows: true` values in the no-shadow readiness reports were therefore misleading telemetry, not proof that shadows were enabled. The corrected fixture clears the shadow in off modes and reports the actual `SpotLightComponent.Shadow` component. Both off-mode lamps now report absent components; on-mode lamps retain medium quality and their authored light sizes.

The final `./scripts/check` passes after the fix: source/resource/provenance checks, strict Swift formatting, app build and hosted Swift Testing on iPhone 17 Simulator. Regression tests verify every model's explicit no-IBL binding, inherited probe configuration and absence of stored shadow components in the sprite off control. [Measured comparisons](room-lighting-phone/top75-controls.json) convert the original 16-bit captures through ImageIO to 8-bit sRGB, then compare the top 75% (2,675,214 pixels), excluding the caption. The 3D indirect toggle changes 678,180 pixels by more than one RGB unit; shadow toggling changes 184,328. The [before/after IBL control](room-lighting-phone/baseline-to-fixed.json) changes 848,021 pixels (31.70%), all darker, with mean absolute RGB difference 41.7737. Same geometry, bake, exposure and direct lights make the explicit IBL binding the meaningful visual change. These are response measurements, not quality/performance scores. The six captured modes separate 3D/sprite, direct/indirect and shadow on/off; a final additional capture verifies the room left on screen.

The update did not uninstall Lauder. Its one pre-existing Documents file remains byte-identical after both previews; the new diagnostic report is the only added Documents file. There were no files in the backed-up Preferences directory before or after. This records those locations, not a complete audit of every app-data location.

## Remaining gates

The lighting method is baked indirect diffuse reflected colour plus live spotlight/shadow-map response. It is not real-time path tracing or a native directional lightmap/probe implementation. Moving actors still lack indirect probes; the sprite actor's cast shadow remains weaker than the real 3D control. Camera-hidden native parts do not cast live direct shadows even though the full source blocks the offline bake. A production cutaway must preserve that separation and exterior interior-concealment rules.

This static preview does not establish gameplay controls, animation, doorway/floor transitions, sustained frame pacing, total resident memory, power/temperature or idle-timer restoration. The next gate is maintainer appearance feedback and Claude's independent review before selecting a production path. No merge or TestFlight upload occurred.
