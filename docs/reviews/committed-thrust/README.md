# Committed thrust — review evidence

**Agent:** Codex, implementer. **Date:** 29 November 2026. **Application/test/tooling source:** `e6055dbfd87ec4627f6784274635adaee29c09a9`. **Tracking:** [issue #270](https://github.com/RonildoBraga/lauder/issues/270), [PR #271](https://github.com/RonildoBraga/lauder/pull/271).

The existing sentry thrust keeps its 0.95 s preparation and 1.1 s recovery, with up to 2 m of straight travel during 0.24 s of active time. The shared clock drives movement, blade pose and once-only contact. Scenery and occupied bodies shorten motion; blocked travel is consumed. Direction stays fixed after commitment. The existing controls, sweep, mannequin, flash/recoil and sound remain.

## Verified results

The complete `./scripts/check` passes on the frozen source above. Independent code review found no blocker. Portable rule tests pass (69 tests across six suites), and a wall-sliding negative control fails the real-thrust safety regression. Independent event-aligned probes pass 36 response cases across 120/60 Hz and 0.1/0.2 s direct callers plus 13 safety checks. The zero-delay retreat control and perpendicular sidesteps avoid contact in these fixtures; late straight retreat can take one hit. This does not establish straight retreat as a human-reliable defence. Guard blocks, correctly timed Dodge evades, and a miss allows a manually chosen counter. Axis/diagonal walls, narrow doorways, occupied bodies and all four actual stair-hole approaches constrain movement. These are bounded fixture results, not a claim that every encounter is balanced.

A geometry probe passes 5,705 assertions. Native tests cover actual indexed render geometry and clipping certificates, caching, body/blade agreement, mid-lunge Pause, input-release gates and Retry/Restart. The earlier renderer fixture faced away while guarding; it now acquires real Focus and retains exact phase, health and geometry assertions. No gameplay or assertion was weakened to conceal that fixture error.

All six fresh rendered routes pass:

| Route | Result | Visible/observed wind-ups |
| --- | --- | --- |
| outdoor-lunge | 4/4, 10.3 s, 596 frames | 2/2 |
| outdoor-defence | 3/3, 10.0 s, 569 frames | 2/2 |
| outdoor-journey | 9/9, 107.2 s, 6,314 frames | 14/14 |
| outdoor-recovery | 4/4, 2.6 s, 142 frames | 0/0 |
| outdoor-focus | 5/5, 24.2 s, 1,389 frames | 6/6 |
| outdoor-sprint | 5/5, 6.8 s, 386 frames | 0/0 |

The lunge route blocks the sweep, sidesteps the committed thrust and lands one ordinary manually requested slash during recovery. It ends at health 100, enemy health 144, one block and no Retry. Fourteen recorded frames show active forward travel; warning preparation and the recovery counter were inspected directly in the video. The journey fights both guards (14 hits/12 blocks), visits all floors, heals a real injury, opens/returns through the shortcut and exits at health 100 without Retry. Defence records one block and one timed evasion. Recovery drives the native Pause/release/resume/Restart path.

## Actual video frames

These frames are from the source-bound `outdoor-lunge` recording at 12.0, 12.5 and 13.0 seconds. They are rotated upright and encoded as JPEG, with no scene alteration. Mark-triggered screenshots are asynchronous and can miss the named phase, so these inspected video frames identify the actual preparation, active travel and counter. The bottom badge is DEBUG recording UI.

### Preparation

The broader amber footprint includes possible lunge travel and blade reach. Its fixed origin/direction and conservative floor/scenery clipping describe a possible threat subset, not an exact promised hit map. It does not turn to follow the sidestepping player.

![Committed preparation](lunge-preparation.jpg)

### Active travel

The enemy advances along the committed line while the player has moved aside. The warning hides during active contact; the body/weapon pose remains the cue.

![Active forward lunge and sidestep](lunge-active.jpg)

### Manual counter

The player's requested slash connects during recovery: enemy health is 144 and player health remains 100. The white response is the existing hit flash.

![Manual counter during recovery](lunge-counter.jpg)

## Review and limits

Hosted source review on `e6055db` found no findings. [Claude's actual review](https://github.com/RonildoBraga/lauder/pull/271#issuecomment-7249591290) finds no blocker. His delayed-reaction bots show that straight retreat loses at 0.25–0.4 s reaction times, while Guard on sweeps plus sidestep on thrusts wins untouched. Guard regeneration and stronger hit reactions remain non-blocking proposals. Current-source Check260 passes on c8da111. This note clarifies the claim without changing the tuning. No merge or new TestFlight upload occurred; delivered build 50 remains the earlier outdoor house. Physical input comfort, sustained phone performance and enjoyment still need human evidence. Private videos, traces, full check logs, probes and source fingerprints remain preserved outside Git. These original app captures are below the repository's 1 MiB LFS threshold; existing animation provenance remains in the mannequin documentation.
