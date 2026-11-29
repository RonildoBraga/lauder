# Quaternion identity review

**Date:** 29 November 2026. **Agent:** Codex, implementer. **Finding:** [Claude's #287](https://github.com/RonildoBraga/lauder/issues/287), raised during his review of #283/#284/#285. The maintainer assigned addressing outstanding findings before merge. This correction follows the separate [stair/structure review](stair-navigation.md).

## Verified cause

A scratch program using the installed Swift/RealityKit SDK independently confirms Claude's diagnosis: `simd_quatf()` has four zero components. Assigning it to an entity preserves that zero value; its vector action erases the intended shield grip offset. The explicit unit quaternion `(0, 0, 0, 1)` preserves the offset.

The same program measures a normalised blend from zero to a 0.6 radian rotation as **0.59999996 radians**. Blending from the explicit identity at weight 0.4 gives **0.24000002 radians**, the intended restrained recoil. These are actual local SDK results, not an inferred animation measurement.

Source **d998efb** corrects four identity uses: the reachable-warning parent, the shield, the living mannequin root and the recoil blend's starting rotation. The historical tests that asserted zero now test meaningful unit rotations, world-space geometry and the resulting hand contact. No shared framework or new dependency is introduced.

## Verification record

The complete `./scripts/check` passes on that application/test source, including shared resources/contracts, mannequin fingerprints, release/recording contracts, historical exporter tests, generated sounds/icon, strict formatting, native build and hosted Swift Testing (**78.262 seconds** native testing). Independent read-only Codex review found no blocker and no remaining default-zero quaternion identity uses in current Apple sources/tests.

New regressions inspect actual shield/socket conversions during ordinary guarded travel in continuous and held modes at three body yaws; the intended back-face grip and actual hand stay within 1 mm. The warning test checks transformed indexed render vertices through the real entity hierarchy. Recoil tests independently measure the 40% angular fraction on real authored samples and preserve unrelated joints; reset/Dodge/death tests check real unit transforms and the expected tip direction.

All **14 fresh rendered routes pass** on the same application/test source, with the actual mode recorded in each summary:

| Route | Assertions per mode | Continuous seconds | Held seconds |
| --- | ---: | ---: | ---: |
| Direct cellar journey | 8/8 | 85.8 | 85.6 |
| Directional defence | 3/3 | 10.0 | 10.0 |
| Interruption/recovery | 4/4 | 2.7 | 2.7 |
| Focus | 5/5 | 26.4 | 25.5 |
| Sprint | 5/5 | 6.8 | 6.8 |
| Committed lunge | 4/4 | 10.5 | 10.5 |
| Upstairs shortcut / Retry / cellar | 8/8 | 76.8 | 76.9 |

Every summary has an empty failure list and passes the **unchanged strict 1 mm natural-grip diagnostic**. The maximum reported left/shield gap is **0 m in every run**, versus 55.737283 mm before this correction. The maximum right-hand gap across both modes is **3.5144318e−8 m**. The journey visits ground/cellar and the shortcut visits all three levels. Route durations are observed simulation times, not matched-frame or phone-performance comparisons.

Private videos, traces, summaries and check logs remain source-bound outside Git. A passing earlier route did not prove these transforms or contact were correct; historical build53 records remain unchanged. [PR #289](https://github.com/RonildoBraga/lauder/pull/289) addresses the finding and requests Claude's recheck; this later result record accompanies the separately approved asset retirement.

The frozen build53 source, archive, symbols and previous captures remain intact. This correction changes no gameplay rules, camera, input, authored Blender poses or assets. Simulator and SDK checks do not establish physical phone performance or controls; no merge, upload or new phone test is claimed.
