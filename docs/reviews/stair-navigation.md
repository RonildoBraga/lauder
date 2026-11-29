# Stair and structure review

**Date:** 29 November 2026. **Agent:** Codex, implementer; independent Codex diff review completed with no actionable findings. **Tracking:** [issue #286](https://github.com/RonildoBraga/lauder/issues/286), [PR #288](https://github.com/RonildoBraga/lauder/pull/288). After the initial sweep, Claude posted [quaternion finding #287](https://github.com/RonildoBraga/lauder/issues/287) from his review of #283/#284/#285. That separate correction is being prepared downstream; it is not included in these baseline measurements.

## Report and cause

The maintainer reported that both stairs failed on a controller with the nearby guard still alive. Builds 52 and 53 have identical gameplay/input source. `DungeonRun` already requires an encounter to be cleared or genuinely disengaged before entering a ramp. Both ground landings are within their guards' leash ranges, so standing beside a staircase does not itself disengage combat. The current rule explains the report without a new rendering regression.

This boundary prevents real cross-floor defects: combat owns flat positions, shared obstacles and no height-aware contact. Removing one entry condition would let a living guard consume ramp collision and continue attacks/pursuit across levels. This review retains the boundary, replacing the active objective with the visible one-line “Stairs blocked: fight or retreat.” Defeat the guard or retreat outside until it returns home and the encounter ends. Stair escape during an active fight would need a separately designed suspend/disengage policy, not a presentation change.

![Actual Simulator combat objective beside the upstairs entrance](stair-navigation/combat-hint.jpg)

The actual rendered journey frame shows the full hint without truncation. It proves presentation of the restriction, not manual controller delivery in Simulator.

The investigation also reproduced an independent input-direction defect. A screen-cardinal input at the fixed 45° yaw becomes a world-diagonal direction with dot product approximately 0.707 against a staircase. The previous `> 0.75` entry threshold rejects it. Changing that bounded check to `> 0.65` accepts ordinary approaches with a small steering margin while retaining level, landing width, dead-zone and inward-direction checks. A broader threshold was rejected because it could recapture lateral departures. This defect predates build53; held poses cannot change floor authority.

## Changes and verification

Application/test source **61cfc911e9aea5ce56fb1635e0013c15bc9e7795** contains the direction correction, concise objective and six unused-declaration removals. No authored asset, sprite system, cross-floor combat policy or dependency was added or deleted.

- The complete `./scripts/check` passes: resource/shared contracts and mutation tests, mannequin fingerprints, release/recording contracts, 54 historical exporter tests, generated sounds/icon, Swift formatting, native build and hosted Swift Testing. Native testing reported **77.211 seconds**.
- Before the correction, both new diagonal round-trip test cases failed to enter; the private endpoint probe rejected all eight camera-relative entry combinations. Afterward, the focused portable suite passes all thirteen cases. The committed tests exercise both side approaches, both stair round trips, smooth height, correct landing handover and floor/lateral/outward safety guards.
- The existing live-combat stair regression now covers both nearby guards with ordinary camera-relative input. It proves the guard remains alive/active, no false clear or level change occurs, the solid entrance remains intact, combat time advances and the exact hint appears.
- Independent read-only Codex review checked the source diff, dead-symbol references, proposed folder ownership, exact 67-file inventory and relative links; it found no actionable issue.

All **seven rendered held-style routes pass** on that application source:

| Route | Assertions | Simulation seconds |
| --- | ---: | ---: |
| Direct cellar journey | 8/8 | 88.2 |
| Directional defence | 3/3 | 10.0 |
| Interruption/recovery | 4/4 | 2.7 |
| Focus | 5/5 | 25.6 |
| Sprint | 5/5 | 6.8 |
| Committed lunge | 4/4 | 10.3 |
| Upstairs shortcut / Retry / cellar | 8/8 | 76.8 |

The journey visits ground/cellar; the shortcut route visits all three levels. Every summary has an empty failure list. Private videos, marked screenshots, summaries, traces and the full check log are retained outside Git. The existing strict 1 mm natural-grip diagnostic still flags the inherited left/shield residual in five routes (maximum 55.737283 mm); passing route assertions must not be presented as passing that absolute visual diagnostic. This task does not change grip fitting or weaken that check. Claude's subsequently received #287 explains the residual and is being addressed separately.

Simulator and portable checks do not establish new physical controller delivery, touch behaviour or phone performance. The maintainer's report is physical feedback; no new phone check or release is claimed by this change.

## Structure and retained material

Every active world element remains 3D. [Sprite organisation](../sprite-asset-pipeline.md) proposes a future production directory, canonical runtime sheets/manifest and ignored intermediates without implementing P1/P2. [The cleanup inventory](../legacy-cleanup-review.md) lists preserved authored files and tool dependencies requiring specific approval. `PartyMotion` remains useful shared collision despite its old name; current mannequin inputs, checkpoint history, provenance and release evidence are retained.

The root default branch still describes the old bridge runtime; the delivered house exists in the unmerged PR stack. Do not remove apparently historical root files using a different branch's dependency graph. This review is prepared downstream of #285, leaving the signed build53 source frozen. No merge or upload is performed.
