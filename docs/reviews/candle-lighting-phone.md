# Candle lighting — physical iPhone follow-up

Codex — implementer. Checked on 1 December 2026 for [#335](https://github.com/RonildoBraga/lauder/issues/335) / [PR #336](https://github.com/RonildoBraga/lauder/pull/336), after the maintainer connected the phone for the proposed lighting check. This follows the [original source-bound experiment](candle-lighting-pilot.md); it does not replace that report's Simulator or native-Mac evidence. [ADR 0033](../decisions/0033-candle-lighting-pilot.md) defines the bounded experiment, and the [plan](../prototype-plan.md#next-gate) owns the remaining gate.

**Outcome:** the two basic static comparisons pass on the physical iPhone: candles affect the indoor actor, and the exterior SUNs do not affect that indoor actor. The broader room/floor isolation matrix remains **inconclusive**, because its exterior and upper positive-response controls are ineffective. The maintainer's visual inspection **did not accept the appearance** and requested a review of the overall lighting approach before further implementation. These two functional passes do not establish the desired visual result, complete lighting acceptance, normal-game integration or performance.

## Source and capture

| Item | Recorded value |
| --- | --- |
| Built source | `166c150b9e31b5e5436d89d96df7e6eb8ee0360f` |
| Implementation/evidence checkpoint | `22413c59e09087d49871c6c1a7c8d3ed2380f747` |
| Direct cable preview | Signed Debug **0.1.0 (59.335)**; no source-code change |
| Physical target | iPhone 13 Pro Max, iOS 27.2.1 |
| Toolchain | Xcode 27.2 |
| Actual in-app GPU | Apple A15 GPU; Apple6 and Apple7 support true |
| Images / viewport | Unscaled 2778 × 1284 captures; 926 × 428 points at scale 3 |
| Neutral image SHA-256 | `9e943ab28aa15a40a2617129a1e84bc259b4d1381da3a8d39983912ab814abb8` |

The captured readiness records use protocol 2 with fresh view/token matches, physical runtime and `filteringSupported: true`. They retain fixed idle poses, orthographic projection at 35° pitch, the checked neutral page, PBR actor materials, alpha threshold 0.5 and depth reads/writes. Implicit environment lighting weight is 0; the separate readability fill is 8. Simulation stays frozen. Metadata establishes bindings and capability; the image comparisons establish the two observed responses.

This uses neutral actor sprites on the existing depth surfaces/normals beside source-derived native 3D room faces. The playable game's full sprite animation families and house images have not been converted to this lighting path. Source-marker geometry stays present in every paired control.

## Basic physical comparisons

The same opaque-actor comparison projects the checked neutral sprite alpha into the actual phone viewport and erodes its edge to exclude background pixels. Both hero pairs sample 4,531 opaque pixels with identical composition.

| Pair | Mean absolute RGB difference | Interpretation |
| --- | ---: | --- |
| `inside` / `inside-no-sun` | **0.00000** | **PASS:** indoor hero unchanged when exterior SUNs are removed; expected ≤ 2 |
| `inside` / `inside-no-candles` | **9.98933** | **PASS:** indoor hero responds to candles; expected > 1 |

These results establish the tested fixed-pose indoor hero behaviour. They do not prove every room surface, actor heading or moving transition is correct.

![Physical iPhone: candles and exterior SUNs enabled](candle-lighting-phone/inside.png)

![Physical iPhone: candles disabled, source markers retained](candle-lighting-phone/inside-no-candles.png)

![Physical iPhone: exterior SUNs disabled, indoor hero unchanged](candle-lighting-phone/inside-no-sun.png)

## Extended matrix and its limit

Nine static views supply all six paired checks; this is complete comparison coverage, not six passing acceptance checks. The basic two pairs above pass again. The remaining pairs are:

| Pair | Mean absolute RGB difference | Interpretation |
| --- | ---: | --- |
| Exterior hero, room candles on/off | 0.00000 | No observed change; inconclusive as an isolation proof |
| Upper sentry, ground candles on/off | 0.00000 | No observed change; inconclusive as an isolation proof |
| Exterior hero, deliberately unfiltered candles | **0.00058854** | **FAIL:** positive control should exceed 1 |
| Upper sentry, deliberately unfiltered candles | **0.00068250** | **FAIL:** positive control should exceed 1 |

The exterior pairs sample 4,531 opaque hero pixels; upper pairs sample 2,442 opaque sentry pixels. The positive controls deliberately allow the same candles to reach those actors without changing their positions. Their negligible response means the corresponding negative pairs cannot show whether light filtering excludes candles correctly. The numerical threshold passes for zero change must not be reported as proven room/floor isolation.

Placement, distance/falloff, power, visible-face orientation/normals or renderer setup could explain weak positive controls. Those are hypotheses, not established causes. The ineffective positive controls also occur on the physical phone; they cannot be explained solely by the Simulator's unsupported backend.

## Next step and remaining limits

Review the lighting/rendering approach with the maintainer before further implementation. [Proposal #337](https://github.com/RonildoBraga/lauder/issues/337) records the researched options and a bounded visual comparison for independent Claude review; it is not an implementation assignment. The visual feedback and two passing basic measurements answer different questions; the latter do not resolve the requested approach review.

If this pilot is continued, its bounded positive controls need repair: inspect actual positions, range, orientation/normals and light response, then choose probe conditions that visibly respond when filtering is deliberately bypassed. Repeat both positive and negative pairs before drawing room/floor isolation conclusions. Keep Blender as the source for authored room/lamp data while evaluating the next proposal.

Moving doorway transitions, other headings/animations, roof/cutaway behaviour and a sprite-rendered room remain unverified. The [plan](../prototype-plan.md#next-gate) retains the approach review and later integration gates; this report assigns no new implementation.

The direct install did not uninstall the app. The pre-install Documents backup contained zero files; this is a specific observation, not a complete audit of preferences or every app-data location. The test does not establish gameplay/controller/touch acceptance, sustained frame pacing, memory/power cost, temperature or idle-timer restoration. The recorded 20-frame readiness point is not a performance measurement. No TestFlight upload or merge occurred; TestFlight build 59 remains the distributed control, while 59.335 is this cable preview.
