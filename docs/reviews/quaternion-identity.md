# Quaternion identity review

**Date:** 29 November 2026. **Agent:** Codex, implementer. **Finding:** [Claude's #287](https://github.com/RonildoBraga/lauder/issues/287), raised during his review of #283/#284/#285. The maintainer assigned addressing outstanding findings before merge. This correction follows the separate [stair/structure review](stair-navigation.md).

## Verified cause

A scratch program using the installed Swift/RealityKit SDK independently confirms Claude's diagnosis: `simd_quatf()` has four zero components. Assigning it to an entity preserves that zero value; its vector action erases the intended shield grip offset. The explicit unit quaternion `(0, 0, 0, 1)` preserves the offset.

The same program measures a normalised blend from zero to a 0.6 radian rotation as **0.59999996 radians**. Blending from the explicit identity at weight 0.4 gives **0.24000002 radians**, the intended restrained recoil. These are actual local SDK results, not an inferred animation measurement.

Source **d998efb** corrects four identity uses: the reachable-warning parent, the shield, the living mannequin root and the recoil blend's starting rotation. The historical tests that asserted zero now test meaningful unit rotations, world-space geometry and the resulting hand contact. No shared framework or new dependency is introduced.

## Verification record

The complete `./scripts/check` passes on that application/test source, including shared resources/contracts, mannequin fingerprints, release/recording contracts, historical exporter tests, generated sounds/icon, strict formatting, native build and hosted Swift Testing (**78.262 seconds** native testing). Independent read-only Codex review found no blocker and no remaining default-zero quaternion identity uses in current Apple sources/tests.

New regressions inspect actual shield/socket conversions during ordinary guarded travel in continuous and held modes at three body yaws; the intended back-face grip and actual hand stay within 1 mm. The warning test checks transformed indexed render vertices through the real entity hierarchy. Recoil tests independently measure the 40% angular fraction on real authored samples and preserve unrelated joints; reset/Dodge/death tests check real unit transforms and the expected tip direction.

Fresh continuous/held rendered routes are underway; completed results will be added below. A passing earlier route does not prove these transforms or contact were correct. Keep the existing strict 1 mm diagnostic and source-bound before measurements; do not relabel old build53 results as passes.

The frozen build53 source, archive, symbols and previous captures remain intact. This correction changes no gameplay rules, camera, input, authored Blender poses or assets. Simulator and SDK checks do not establish physical phone performance or controls; no merge, upload or new phone test is claimed.
