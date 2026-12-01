# Shared sunset lighting verification

Codex — implementer. Checked on 1 December 2026 for [#333](https://github.com/RonildoBraga/lauder/issues/333) / [PR #334](https://github.com/RonildoBraga/lauder/pull/334), stacked on #331 and #328. Implementation/capture commit `1cfb10900212693500a2daa844bfbf981890092c`; subsequent documentation changes do not change those inputs. The maintainer requested a sunset atmosphere with shared Blender, sprite and native lighting. Earlier reports remain evidence for their own source versions.

**Maintainer correction:** interiors must be candlelit, rather than receiving the same sunset as outdoors. This report verifies the current global-light prototype; passing checks does not make that visual assumption acceptable. PR #334 stays a draft while the [next lighting gate](../prototype-plan.md#next-gate) is refined. No room lighting, neutral-sprite relighting or doorway transition is implemented by this report.

## Source and scope

| Artifact | Value |
| --- | --- |
| Saved house source | 480,561 bytes; SHA-256 `ecb7cdf41bc2fa89382a362c10b384867609e86633abb575def4e7a9198ef34b` |
| Schema-2 world JSON | SHA-256 `d05624b8c46f05863c89fdad49a462870006c62c4e37e81bced3eaede5874f2c` |
| Geometry parity | Layout and presentation compare exactly equal to the preceding schema-1 export |

The 408 existing objects remain; two actual SUNs bring the total to 410. The separate Lighting Collection stays visible in all four floor View Layers. The warm key is about 22 degrees above the horizon; a cooler fill preserves opposite-face readability. The exported profile reads actual saved lamp orientation, colour and energy plus scene exposure. Source metadata links lamp IDs, without a second numeric rig. Gameplay, collisions, room visibility, floor browsing and the camera are unchanged.

The [pipeline](../sprite-asset-pipeline.md#shared-lighting) owns the maintained contract and budgets; [ADR 0032](../decisions/0032-shared-sunset-lighting.md) explains the decision. Native intensity uses empirical calibration, not an assertion of physical Blender/lux equivalence. Baked Unlit images do not dynamically respond to native lights. Cross-part baked shadows/AO remain disabled so hiding a roof does not leave its shadow painted onto a room.

## Authoring and captures

- **PASS:** five portable shared-lighting tests, ten portable world tests and 37 headless saved-source controls. All four floor presets reload and export identical JSON. Actual light-only edits change the profile while retaining geometry; malformed/missing/extra/hidden/wrong-type/scaled/shadowed lights and incompatible colour settings reject.
- **PASS:** live Blender session replaces only the obsolete bridge panel, preserves MCP and shows the current sunset lights. The current session panel and all geometry are inspected below. Registration does not install an add-on, save, export or launch the app.
- **PASS:** separate preview control checks show valid rig → scene-lit Material Preview, Solid restore, and invalid/hidden rig rejection before switching from Solid. The saved source hash remains unchanged. Preview operators are unavailable outside a 3D View. Intentionally hiding lights while already in Material Preview is not automatically repaired; Solid editing remains available.
- **PASS:** genuine hero, sentry, house and workshop bakes after producer freeze. All four manifests carry the same resolved profile and world fingerprint; actual SUN colour/direction/energy records validate against it. No old capture fingerprints were relabelled. Both runtime geometry snapshots were freshly exported from the built app.
- **PASS:** hero 416 frames / 3 pages; sentry 736 frames / 4 pages; house 133 instances / 66 archetypes / 1 page. Combined logical RGBA8 is **108,633,344 bytes (103.600830 MiB)** under the unchanged 112 MiB gate. The house still exceeds its provisional 8 MiB target while satisfying its explicit 32 MiB bound. The separate workshop has 26 boxes / 156 faces / 3,769,920 bytes. These are image allocations, not measured GPU residency.

![Saved house and current sunset preview panel](sunset-lighting/blender-preview.png)

## App checks

- **PASS:** full `./scripts/check`, including portable validators/mutations, standalone sampler compile, formatting, app build and hosted Swift Testing. Native-test interval: **164.189 seconds**. New native cases cover strict lighting validation, failure before world construction and actual DirectionalLight orientation, colour and calibrated intensity.
- **PASS:** Release Simulator build and independent bundle audit: exact checked world JSON, three scene manifests, eight scene PNG pages and the retained workshop's three resources (15 total). No authored Blender or Python source is bundled.

- **PASS:** four input-driven rendered Simulator routes, **22 steps / 8,545 frames**, with actual scene sprite bindings checked on every frame:

| Route | Steps | Frames |
| --- | ---: | ---: |
| `outdoor-journey` | 8/8 | 5,249 |
| `outdoor-pressure` | 4/4 | 1,390 |
| `outdoor-cutaway` | 6/6 | 1,764 |
| `outdoor-recovery` | 4/4 | 142 |

These repeats cover mission completion, cellar traversal, two-enemy cross-floor pursuit, sealed cutaways and Pause/Resume/Restart. Other route results remain attributed to earlier reports. Room and cellar route captures show distinguishable actors, weapons and stair edges; this is visual inspection of the current greybox rather than artistic acceptance or a phone-performance result.

- **PASS:** six fixed scene-sprite views: workshop, entrance, stairs, ramp, upper and cellar. Visual inspection confirms visible actors and readable floor/stair edges under the current global lighting. These frozen fixtures do not establish traversal or candlelit interiors.
- **PASS:** actual no-argument Release launch remains alive and shows the scene-sprite world and normal controls after settling. This is a startup/packaging result, not a cold-start timing claim.

![Normal Release startup with the current global sunset candidate](sunset-lighting/release-startup.png)

## Limits and handoff

This is a fixed stylised sunset, without sky/weather/time-of-day simulation or dynamic image shadows. Renderer matching is approximate. Simulator checks do not establish physical controller/touch acceptance or sustained iPhone memory/frame pacing. No phone install, TestFlight upload, merge or deployment is assigned; delivered build 59 remains unchanged. Independent Claude review is a separate gate before any later authorised merge/delivery.
