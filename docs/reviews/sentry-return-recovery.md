# Sentry return through the entrance

**Date:** 29 November 2026. **Agent:** Codex, implementer. **Tracking:** [issue #286](https://github.com/RonildoBraga/lauder/issues/286), [integration review finding](https://github.com/RonildoBraga/lauder/pull/291#discussion_r4730446256).

The hosted review found a real retreat failure beyond the previously tested centred routes. On source `82ed45e`, ordinary player movement can draw a committed thrust through the east entrance, then bring the guard south along the exterior wall. After the hero retreats to `(8, -3)`, the direct return-home target leaves the guard near `(2.682, -1.498)` against solid scenery. Waiting does not disengage the encounter, so stairs remain blocked. Two independent ordinary-input probes reproduce it without state injection, including 30/60/120 Hz callers.

The correction retains a bounded trail of the **sentry's own resolved movement**, including committed lunges. Scenery-clear shortcuts compress that trail; returning uses the earliest reachable retained point. It does not follow player footsteps, add authored navigation data or move through a wall. Capacity is 64 turn points; a further obstructed pursuit step is refused and ordinary return is latched, without cancelling an owed action. Existing home/recovery conditions still own disengagement. It grants no kill, healing or teleport.

The new `outdoor-retreat` route uses the same live input/simulation path as the other rendered checks. It lures the real thrust outside, travels around the exterior corner, retreats beyond the leash, waits for the guard's actual return/disengagement, then re-enters and requires a fresh guard without healing the hero. Source contracts keep its name synchronised with the runner.

The complete `./scripts/check` passes, including native build and hosted Swift Testing (**77.940 seconds** native testing), all eight headless routes, active-resource/release/recording contracts, mannequin provenance and privacy tests. The focused portable suite passes 17 tests across three suites; restoring direct-home steering in a private negative control makes the new doorway regression fail at the reported wall. The capacity fixture fills all 64 points, rejects an extra blocked turn without changing the route and retraces clear segments home. Independent source/route review finds no actionable issue.

Actual rendered results are recorded in the integration PR discussion against its fixed source commit. No phone test, performance acceptance or upload is inferred from the local checks.
