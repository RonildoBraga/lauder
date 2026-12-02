# ADR 0032 — shared Blender-authored sunset lighting

**Date:** 1 December 2026. **Status:** retained source-profile and preview foundation. [ADR 0038](0038-sprite-only-presentation.md) supersedes the original global-sunset capture policy and native/workshop comparisons. **Original tracking:** [#333](https://github.com/RonildoBraga/lauder/issues/333). The [plan](../prototype-plan.md) owns current checks, review and delivery gates. No merge or deployment is authorised by this record.

The complete [original sunset-only decision](https://github.com/RonildoBraga/lauder/blob/fe92800895f0b20a91addb6d6afd0f616c75c44b/docs/decisions/0032-shared-sunset-lighting.md) remains at the preserved native checkpoint.

## Context

The maintainer accepts shared Blender lighting for the authored world, sprite production and native presentation, replacing the obsolete black Game Look preview, and requests a sunset atmosphere. Existing captures used independently fixed lighting settings. Changing only native lights cannot relight already baked Unlit images, while a separate editor look can misrepresent the game's content.

Keep the current house, four floor-isolation View Layers, fixed camera, gameplay and depth/visibility ownership. This task changes lighting ownership and atmosphere; it adds no time-of-day simulation, new environment or rendering engine.

After viewing the initial candidate, the maintainer clarified that interiors must be candlelit. The global-sunset pilot and its proposed room diagnostic are historical. Current house captures and the actor-colour field use the production sunset/candle rig described in the [pipeline](../sprite-asset-pipeline.md#shared-lighting).

## Decision

Author the key and fill as actual SUN objects in the saved house's **Lighting** Collection. A low warm key establishes sunset direction; a cooler fill keeps opposite faces readable. Scene metadata references stable light IDs rather than duplicating directions, colours or energies.

World resource schema 2 carries one lighting profile, version 1, ID `sunset`: exposure plus key/fill emission directions in runtime XYZ, sRGB `colour` and SUN `energy`. The canonical [pipeline](../sprite-asset-pipeline.md#shared-lighting) defines units, consumers and capture requirements. Export actual saved light properties; reject invalid or missing current lighting rather than substituting an unrelated recipe or old native default.

House captures and the baked actor-colour field consume the checked production lighting source. Actors use a neutral capture recipe; workshop comparisons are retired. The simple outdoor terrain/cue lights consume the world profile with an empirical strength mapping of `energy × 1000`. This is calibration, not a universal Blender-to-lux conversion or a promise of renderer parity. Preview/capture exposure does not make Unlit images dynamically relightable. Lighting edits require deliberate export and affected fresh captures.

The original sunset-only pilot disabled cross-part shadows. Current production bakes instead preserve static physical-light occlusion independently of camera cutaways, under ADR 0038: hidden roofs and walls still block candles/sun while actors and movable gates do not create permanent transport. Preserve existing depth surfaces, opaque caps, room concealment, collisions and the four editing views. Assess readability outdoors, inside and on stairs, not from one attractive editor angle.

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
2. House/field bakes and neutral actor recipes record their actual checked lighting sources and producer provenance. No stale native fallback remains.
3. Run current source/mutation checks, the full standard check and actual Release sprite startup; inspect ordinary outdoor/indoor/stair routes. Retired native-light tests are not a current requirement.
4. Verify the session preview reads current content; registration/mode selection leaves geometry and saved files untouched and does not install/autoload anything. Light controls are intentional scene edits. Record readability, image allocation and known baked-light limitations against the tested source.
5. Request independent review before any separately authorised merge or delivery. Prior reports and TestFlight 59 remain attributed to their original sources.

## Relationship to earlier decisions

This amends the independently fixed lighting portions of [ADR 0030](0030-scene-sprite-presentation.md) and extends the content authority in [ADR 0031](0031-blender-level-authoring.md). Their fixed camera, image/depth ownership, budgets and source-bound evidence remain applicable.
