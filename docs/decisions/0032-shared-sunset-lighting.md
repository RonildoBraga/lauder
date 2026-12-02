# ADR 0032 — shared Blender-authored sunset lighting

**Date:** 1 December 2026. **Status:** implemented candidate; interior-lighting refinement pending. **Tracking:** [#333](https://github.com/RonildoBraga/lauder/issues/333). The [plan](../prototype-plan.md) owns current checks, review and delivery gates. No merge or deployment is authorised by this record.

## Context

The maintainer accepts shared Blender lighting for the authored world, sprite production and native presentation, replacing the obsolete black Game Look preview, and requests a sunset atmosphere. Existing captures used independently fixed lighting settings. Changing only native lights cannot relight already baked Unlit images, while a separate editor look can misrepresent the game's content.

Keep the current house, four floor-isolation View Layers, fixed camera, gameplay and depth/visibility ownership. This task changes lighting ownership and atmosphere; it adds no time-of-day simulation, new environment or rendering engine.

After viewing the candidate, the maintainer clarified: the house interior is lit by candles. The single global sunset profile implemented below is a verified pipeline experiment, not the final interior design. Keep #334 a draft. A bounded exterior/room-lighting pilot is proposed in the plan; no alternative renderer or new light schema is silently adopted here.

## Decision

Author the key and fill as actual SUN objects in the saved house's **Lighting** Collection. A low warm key establishes sunset direction; a cooler fill keeps opposite faces readable. Scene metadata references stable light IDs rather than duplicating directions, colours or energies.

World resource schema 2 carries one lighting profile, version 1, ID `sunset`: exposure plus key/fill emission directions in runtime XYZ, sRGB `colour` and SUN `energy`. The canonical [pipeline](../sprite-asset-pipeline.md#shared-lighting) defines units, consumers and capture requirements. Export actual saved light properties; reject invalid or missing current lighting rather than substituting an unrelated recipe or old native default.

Hero, sentry, house and retained workshop captures resolve the generated world profile. Native directional lights consume that same profile with an empirical strength mapping of `energy × 1000`. This is calibration, not a universal Blender-to-lux conversion or a promise that both renderers produce identical pixels. Preview/capture exposure does not make Unlit images dynamically relightable. Lighting edits require deliberate export and affected fresh captures.

Keep cross-part baked shadows/AO disabled: hiding a roof must not leave a shadow painted on the floor. Preserve existing depth surfaces, opaque caps, room concealment, collisions and the four editing views. Sunset readability must be assessed outdoors, inside and on stairs, not from one attractive editor angle.

## Blender preview

Use the current project's `blender/lighting/preview.py`, registered for the session through Blender's Text Editor or the MCP equivalent. The **Lauder lighting** panel in the **Lauder** tab provides **Sunset preview** for validated scene-lit Material Preview and a separate **Solid editing** action. The [house guide](../../blender/levels/house/README.md#lighting-preview) owns the UI instructions. This is a project script, not the retired bridge extension or an installed/autoloaded add-on. Registration/preview must not save, export or start gameplay.

## Alternatives and consequences

| Option | Assessment |
| --- | --- |
| Tune Blender, capture recipes and native lights independently | Rejected: repeated values and divergent looks obscure what is actually being tested |
| Change native lights without rebaking images | Insufficient: Unlit sprite pixels retain their original lighting |
| One checked source profile with calibrated consumers | Selected: shared intent and provenance while preserving the current image/depth pipeline |
| Add runtime sprite relighting, weather or a general lighting framework | Outside this task; requires a demonstrated gameplay need and separate design |

The profile is a maintained content contract. Normal portable checks must validate it without Blender; saved-light mutation controls prove export authority. Actual renderer comparisons remain necessary because shared numbers alone do not establish visual parity or mobile performance.

## Verification gates

1. Saved SUN edits drive export; invalid IDs, light types, directions, colours, energies and exposure reject. All four floor views retain complete export and the open artist scene is preserved.
2. Every capture family reads the checked world profile and records honest source/producer provenance. No independent recipe lighting or stale native fallback remains.
3. Run source/mutation checks, native loader/light tests and the full standard check; inspect ordinary outdoor/indoor/stair routes and normal Release startup.
4. Verify the session preview reads current content; registration/mode selection leaves geometry and saved files untouched and does not install/autoload anything. Light controls are intentional scene edits. Record readability, image allocation and known baked-light limitations against the tested source.
5. Request independent review before any separately authorised merge or delivery. Prior reports and TestFlight 59 remain attributed to their original sources.

## Relationship to earlier decisions

This amends the independently fixed lighting portions of [ADR 0030](0030-scene-sprite-presentation.md) and extends the content authority in [ADR 0031](0031-blender-level-authoring.md). Their fixed camera, image/depth ownership, budgets and source-bound evidence remain applicable.
