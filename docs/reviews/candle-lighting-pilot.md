# Aligned house and candle-lighting diagnostic

Codex — implementer. Checked on 1 December 2026 for [#335](https://github.com/RonildoBraga/lauder/issues/335), following the unmerged sunset candidate in [#334](https://github.com/RonildoBraga/lauder/pull/334). The maintainer assigned equal house footprints and the bounded candle comparison. [ADR 0033](../decisions/0033-candle-lighting-pilot.md) defines scope; the [plan](../prototype-plan.md) owns current gates. Earlier reports retain their original source versions.

Implementation/evidence commit `22413c59e09087d49871c6c1a7c8d3ed2380f747`; subsequent report-only changes do not change application or capture inputs.

**Later physical follow-up:** the [iPhone report](candle-lighting-phone.md) records the authorised cable preview and two passing basic comparisons, plus ineffective exterior/upper positive controls. The sections below retain the original pre-phone checkpoint and its limitations.

**Outcome:** the house alignment is implemented. The candle diagnostic is implemented, but room lighting is **not accepted for normal gameplay**. The tested Simulator GPU lacks the required light-filtering capability and visibly leaks sun indoors. Limited native-Mac observations are recorded separately; iPhone acceptance and performance remain unverified. No merge or deployment is assigned.

## Saved source and house alignment

| Artifact | Value |
| --- | --- |
| Saved house | 468,159 bytes; SHA-256 `ca67752827a7129743b6ae260cb39646ebe79699f6f2db75c0fb33866210a694` |
| Schema-2 world JSON | SHA-256 `a18d57c0f17d91944bc0175a2c521f708018d199cb74994104a2b87f01521663` |
| Candle definition | SHA-256 `f0c919313a8c3a86f8875ddd8ca2f31dbb4b3bd95a5a3354c857c1894ddd5b41` |

The ground's **20 × 9 metre interior** is now shared by cellar and upper floor. All four exterior wall planes align vertically. Existing ground rooms, doors, mission markers and both stair endpoints are retained; floor slabs retain their stair openings. The upper roof expands to cover the footprint. Two obsolete lower roofs and four dependent semantic helpers are retired. Interior partitions remain deliberate room-layout choices rather than a requirement that every storey have identical rooms.

The saved file has 407 objects, 180 exported visual nodes and 131 house sprite instances. **All levels**, **Cellar only**, **Ground only** and **Upper only** remain authoring View Layers. The live editor's unsaved state was not saved over the checked source.

- **PASS:** 48 independent headless source controls, with canonical source unchanged. Floor presets reload/export identically; arbitrary saved-object edits, light/source links, ownership and rejection cases remain covered.
- **PASS:** 11 portable world tests. Alignment assertions require four complete exterior shell sides on both resized floors, common floor bounds and retained stair holes.
- Geometry-specific native tests and the west-clearance playtest waypoint now derive their samples from the real expanded shell. Their assertions remain intact; routes still use ordinary movement rather than injected outcomes.

## Lighting and image boundary

Two actual tagged POINT lights and a hidden room volume live in the same saved house. A separate checked pilot JSON/receipt links their properties and the existing exterior doorway; world schema 2 and the retained SUN profile remain unchanged. Publishing rejects invalid doorway planes/elevations, malformed lamps and aliased destinations before writing either export. Ordinary checks require no Blender.

The comparison uses **16 neutral idle frames**: eight headings each for hero and sentry, captured with Emission/albedo and no baked illumination. They use the existing depth geometry/normals with PBR materials. A source-derived native **3D room** is the environment control; the existing house images have not been relit. Per-face and per-actor render layers distinguish exterior, room and upper controls. Camera visibility and lighting ownership remain separate. Native candle intensity is explicitly calibrated at authored energy × 100, not a physical watts-to-lumens claim; a small cool readability fill remains separate from sunset.

The Debug fixture freezes simulation and reports actual active materials, texture bindings, alpha/depth settings, viewport, light layers and in-app Metal capabilities after readiness. White hit flashes retain their own Unlit binding. Source markers stay identical in candle-on/off pairs. Screenshot comparisons use eroded opaque sprite-alpha masks, not background rectangles. Deliberately unfiltered candle controls test whether the exterior/upper actor can respond at the same range. All six paired comparisons are required for acceptance; partial or unsupported runs return diagnostic status.

| Image family | Frames / instances | Logical RGBA8 bytes |
| --- | --- | ---: |
| Hero control | 416 frames / 3 pages | 33,395,968 |
| Sentry control | 736 frames / 4 pages | 61,442,048 |
| House | 131 instances / 58 archetypes / 1 page | 15,826,944 |
| Neutral idle diagnostic | 16 frames / 1 page | 2,554,880 |
| Combined | | **113,219,840 (107.974854 MiB)** |

All five image captures, including the separate workshop control, were genuinely rerun after producer freeze. The aggregate remains below the unchanged **112 MiB** gate; the diagnostic is below **4 MiB**. The house still exceeds its provisional 8 MiB target while satisfying its explicit 32 MiB ceiling. The mutually exclusive workshop control is 26 boxes / 156 faces / 3,769,920 bytes. These are logical image allocations, not measured GPU residency. Portable capture/receipt mutation checks pass, including nine candle cases.

## Rendered results

The Simulator's actual in-app Metal device identifies itself as **Apple iOS simulator GPU**, with Apple6/Apple7 support false. Apple's [render layer](https://developer.apple.com/documentation/realitykit/renderlayercomponent), [directional-light filtering](https://developer.apple.com/documentation/realitykit/directionallightcomponent/layers) and [point-light filtering](https://developer.apple.com/documentation/realitykit/pointlightcomponent/layers) require Apple6 support. Setting layer metadata on this backend does not prove filtering. The fixture visibly labels it unsupported; normal gameplay does not adopt this path.

The current Debug app completed **18 views / six paired comparisons**, capture protocol 2. The runner returned **2 (unsupported diagnostic)** with `comparisonComplete: true`, `filteringSupported: false`, `passed: false`. Earlier captures were not substituted: one cached-app attempt stopped before the new controls, leading to an explicit protocol check and a fresh build/complete rerun. Earlier candle contribution was also not accepted because toggling a visible source marker could contaminate that measurement; the final run keeps markers fixed.

| Opaque-actor RGB comparison | Mean absolute difference | Result |
| --- | ---: | --- |
| Indoor sun on/off | 33.75585 over 3,932 pixels | **FAIL**, expected ≤ 2 |
| Indoor candles on/off | 4.90234 over 3,932 pixels | Positive response, expected > 1 |
| Outdoor candles on/off | 0.00085 | Uninformative alone |
| Upper actor candles on/off | 0.00031 over 2,157 pixels | Uninformative alone |
| Exterior unfiltered positive control | 0 | **FAIL**, expected > 1 |
| Upper unfiltered positive control | 0 | **FAIL**, expected > 1 |

The two near-zero negative comparisons do not establish point-light filtering: their positive-response controls fail too. They remain failed/unsupported evidence. A brighter shield demonstrates indoor lamp response, not isolation or production acceptance. Covered-roof, cutaway, doorway, opposite-side actors and active white-flash views were also captured; these static fixtures do not establish a moving doorway transition or normal cutaway-policy integration.

![Unsupported Simulator: indoor fixture with exterior sun enabled](candle-lighting-pilot/simulator-inside.png)

![Same indoor fixture with exterior sun disabled: the visible change is a failed isolation check](candle-lighting-pilot/simulator-inside-no-sun.png)

A private, uncommitted project copy built the same Swift source for **Mac Catalyst**, without changing the public app's supported platforms. Its actual in-app **Apple M3 Max** device reports Apple6/Apple7 support true. Visual inspection of three matching views showed candle warmth on the nearby shield, with fixed markers in both controls, and removing SUNs changed exterior-facing wall tops while the room/actors retained their appearance. These are **qualitative observations**, not the complete six-pair numeric acceptance suite. Native fixture metadata was retained privately. This is not an iPhone run, mobile-performance result or decision to ship a Mac app.

## Application checks and remaining gate

- The full standard `./scripts/check` passes after the reviewed loader/marker fixes, including portable validators/mutations, standalone sampler compilation, formatting, app build and hosted Swift Testing (**164.614 s** native-test interval). New native cases cover room links, crop/pivot validation, overflow-safe rectangles, active render/material ownership and fixed counterfactual geometry.
- Release Simulator build and independent bundle audit preserve 18 checked resources byte for byte, including world/candle JSON, four scene manifests, nine scene image pages and the separate workshop resources. No Blender/Python sources are bundled.
- A no-argument Release launch shows the normal scene-sprite world and controls after settling, without a fixture flag or asset failure. This is a startup/packaging check, not a cold-start timing or phone result.
- Five ordinary **3D-control** routes pass: journey, shortcut, pressure, wall contact and cutaway — **40 steps / 14,088 frames**. They cover both stairs, mission completion, upper shortcut, pursuit and exterior restoration on the expanded building.
- Four ordinary **scene-sprite** routes also pass, with actual sprite bindings validated on every frame — **32 steps / 8,899 frames**:

| Scene-sprite route | Steps | Frames |
| --- | ---: | ---: |
| Upstairs/shortcut | 8/8 | 4,580 |
| Cross-floor pressure | 4/4 | 1,349 |
| Exterior wall contact | 14/14 | 1,259 |
| Closed-house cutaway/restoration | 6/6 | 1,711 |

The upstairs and cellar captures show visible actors, weapons and stair edges on the resized floors. These repeats establish source-bound Simulator behaviour, not physical controls, multi-touch, sustained phone performance or artistic acceptance.

![Scene-sprite upstairs route on the expanded upper floor](candle-lighting-pilot/aligned-upper.jpg)

![Scene-sprite cellar pursuit on the expanded cellar floor](candle-lighting-pilot/aligned-cellar.jpg)

Normal gameplay retains the baked sunset control while this lighting experiment remains unaccepted. Animated neutral clips, doorway blending, candlelit environment sprites, daylight spill and sustained iPhone cost are outside this bounded proof. Independent Claude review and supported-target lighting verification remain required before any separately authorised integration, merge or delivery. TestFlight build 59 is unchanged.
