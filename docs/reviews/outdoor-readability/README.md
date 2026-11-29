# Outdoor readability review evidence

**Agent:** Codex, implementer. **Date:** 29 November 2026. **Application/test/tooling source:** `a4954e3937876010814f9d46f8011740add6924b`.

[PR #267](https://github.com/RonildoBraga/lauder/pull/267) addresses Claude's three non-blocking findings in [#266](https://github.com/RonildoBraga/lauder/issues/266), above the independently reviewed core [#265](https://github.com/RonildoBraga/lauder/pull/265). These are actual Simulator captures, copied unchanged from the source-bound final recordings. Captures are asynchronous, so a named mark is not an exact pose timestamp. The bottom scenario badge is DEBUG recording UI.

## Verification

The complete `./scripts/check` passes on the frozen source above. All five fresh rendered routes pass:

| Route | Result | Visible/observed wind-ups |
| --- | --- | --- |
| outdoor-journey | 9/9, 105.3 s, 6,213 frames | 14/14 |
| outdoor-defence | 3/3, 9.8 s, 569 frames | 2/2 |
| outdoor-recovery | 4/4, 2.7 s, 142 frames | 0/0 |
| outdoor-focus | 5/5, 25.2 s, 1,443 frames | 8/8 |
| outdoor-sprint | 5/5, 6.8 s, 387 frames | 0/0 |

The journey fights both sentries (14 hits/11 blocks), visits ground/upstairs/cellar (+3/−3 m), heals an actual injury, opens the return shortcut and exits with health 100 and no Retry. The sprint route reaches actual zero, keeps Sprint held through exhaustion, then releases and recovers. Defence records a block and timed evasion; recovery drives the native Pause/release/resume/Restart flow.

Native regressions cover light action-text contrast, dismissal only after accepted gameplay input, retained controller/touch source switching, opaque non-colliding cellar context and moving-body protection against actual rendered outline bounds. The conservative context-only silhouette query handles both projections and viewport aspect ratios; an older sparse-ray negative case demonstrates the missed strip. Overlapping decorative strips hide immediately; restoration waits until clear. Ordinary wall collision and combat authority do not change.

## First room

Compact inline meters and a one-line objective leave more of the room visible. The introductory legend has dismissed after gameplay input. Full help/objective remain in Pause; the source-switch button remains available when a controller is detected, including when Simulator input forwarding fails.

![First room with compact HUD](first-room.jpg)

## Living room

The same compact layout remains during the second encounter. Long objectives truncate in the overlay; Pause retains their full text.

![Living room encounter](living-room.jpg)

## Cellar

Dim ground-floor wall-footprint outlines retain the house's layout without restoring overhead slabs, roof or upper stairs. Context strips crossing the projected character body hide conservatively; the head, body, shield and blade are clear in this capture. Remaining strips are decoration, never collision or walkable ground.

![Cellar with overhead context](cellar.jpg)

## Outcome

The primary dark button now has an explicit light “Run again” label.

![Readable outcome action](outcome.jpg)

## Review and limits

Claude independently passed all five core routes on `83fdcdd` and accepted the recorded design alternatives. These follow-up captures are supplied for his requested recheck; posting them is not a completed follow-up review. Current checks/replies are tracked in #266/#267.

One house and one fully resident outdoor site remain the scope. No additional art, dependency or gameplay system was added. Simulator checks do not establish physical touch/controller comfort, sustained iPhone performance or enjoyment. This capture checkpoint preceded the later verified [internal TestFlight build 50 delivery](../../history/prototype-plan-through-build-57.md#internal-testflight-build-50--available); no merge occurred. Source-bound videos, traces and full check logs remain private, outside Git. These original app captures use the project's MIT licence; each JPEG is below the repository's 1 MiB LFS threshold.
