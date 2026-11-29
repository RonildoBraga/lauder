# Cellar mission — Simulator review

Application/test/tooling source: **04cd61e6d21a89f275f91f5e02910bea2fd62292**. [PR #274](https://github.com/RonildoBraga/lauder/pull/274), tracked in [#272](https://github.com/RonildoBraga/lauder/issues/272). The complete standard check and all seven fresh rendered routes pass. Later documentation/images change no application, tests, tooling or resources. This mission is not included in TestFlight build 51.

| Route | Result | Wind-up cues |
| --- | --- | --- |
| outdoor-defence | 3/3, 10.0 s, 568 frames | 2/2 |
| outdoor-focus | 5/5, 26.4 s, 1,512 frames | 8/8 |
| outdoor-journey | 8/8, 88.2 s, 5,186 frames | 14/14 |
| outdoor-lunge | 4/4, 10.5 s, 598 frames | 2/2 |
| outdoor-recovery | 4/4, 2.7 s, 141 frames | 0/0 |
| outdoor-shortcut | 8/8, 76.8 s, 4,523 frames | 10/10 |
| outdoor-sprint | 5/5, 6.8 s, 387 frames | 0/0 |

The direct journey clears both front-room guards, takes a real injury, heals and recovers the package, opens the inside latch and exits at health 100 without visiting upstairs. The shortcut route first earns the upstairs control after the workshop fight, suffers a real combat death and uses native Retry. It verifies the door persists while per-life state resets, then walks the rear route, collects at full health and exits with both sentries uncleared and the medical reserve unused. Aggregate level history includes the pre-death upper visit; final cleared encounters/hit counters describe the reset life. The two route timings are different scripted demonstrations, not a human difficulty or speed comparison.

Native tests cover once-only package/heal/door events, no pickup through another floor, later injury after full-health pickup, empty-handed exit rejection, closed-door collision, guard 1 activating before guard 0 is cleared, one active encounter, stair safety and Retry/Restart. The new fixtures use ordinary movement/combat and a real injury/retreat; they inject no package, health or outcome. The existing combat clock, geometry, input and renderer boundaries remain authoritative.

## Inspected rendered views

The upstairs door control is green after it opens the rear entrance. This is a frame extracted from the actual shortcut video, rotated upright; the camera retains its 35° orthographic framing.

![Upstairs door control open](upstairs-control.jpg)

The quieter retried route collects the package at full health. Its flat empty package marker sits beside the still available medical cross.

![Full-health package pickup with unused medicine](full-health-package.jpg)

On the direct route, a real injury has consumed medical healing as well as collecting the separate package.

![Package recovered and real injury healed](injury-healed.jpg)

The outdoor exit completes the package mission even with both reset sentries uncleared.

![Mission complete after the quiet route](mission-complete.jpg)

## Limits and next review

Marked screenshots are asynchronous and are not exact simulation timestamps. Video, traces, summaries, full check logs and source fingerprints remain private; these selected JPEGs are ordinary Git review evidence. This is still one resident greybox house, one active local encounter, proximity interactions and a per-life package flag. The rear corridor is an authored quiet activation route, not a stealth system. No new inventory, enemy pathfinding, art or input is claimed.

Independent implementation review found no blocker. Claude is requested to challenge whether the optional upstairs detour is worth its travel, the rear route reads fairly, healing remains independent and death persistence is understandable. Posting a request is not completed review. Simulator proof does not establish physical touch/controller comfort, sustained iPhone performance or enjoyment. Main/the stack remain unmerged; no mission release has occurred.
