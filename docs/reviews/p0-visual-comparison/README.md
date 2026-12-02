# P0 — continuous versus stepped mannequin motion

Application, tests and tooling source: **e13a12fbb7fc0379dffd21a2d71d2a1df8cbd3e7**. [PR #283](https://github.com/RonildoBraga/lauder/pull/283), tracked in [#278](https://github.com/RonildoBraga/lauder/issues/278) under [#277](https://github.com/RonildoBraga/lauder/issues/277). Proposal feedback was addressed in PR #282 before code. The [capture contract](capture-contract.md) records axes, scale, camera and limits; this record reports actual validation.

## Scope and interpretation

Both Debug arms use the existing house and 17-bone mannequin, orthographic 35° pitch / 45° yaw, materials, lights and no-authored-shadow baseline. The control samples continuously. The stepped arm rounds only the mannequin’s drawn facing to eight headings and holds base poses at 12 Hz, with immediate state/phase/reaction refreshes. Authoritative position/facing, sword aim/contact, live grip fitting, hit flash, camera and game clocks remain continuous. No new art, Blender mutation, scene, renderer framework, sprite atlas or production-camera change is included.

The full standard check passes: contracts, mannequin resource, release tooling, recording lifecycle, Blender extension, generated sounds/icon, strict Swift formatting, Debug build and Swift Testing on an iOS 27 iPhone Simulator. A separate Release Simulator build also passes. Three focused native tests include paired checks of identical real-input route state through all storeys, stairs, Focus and actual death/Retry, shared root/ground-pivot/camera registration, Pause/release/native Restart, and capture basis/footprint. Additional focused tests cover held cadence, per-frame travel, blocked stops, action-clock ownership, state/reaction transitions, reset, sector edges and honest grip diagnostics. Independent static review found no additional blocker; the known contact limitation remains a visual acceptance issue.

The seven rendered routes below test rules and outcomes, not visual adoption. They are separate adaptive real-input runs, not identical simulation timestamps or a timing/difficulty comparison. The paired native test supplies the identical-input regression proof. Simulator timings are not phone-performance evidence.

## Rendered route results

All **14/14** recordings pass their rules/outcome assertions. Both shortcut runs visit ground/upper/cellar (−3 m to +3 m), perform an actual death/Retry, retain the door, recover the package with no kills and return at 100 health with medicine unused. Every observed wind-up has a cue. Grip residual columns are millimetres, right / left, across enabled hero and enemy.

| Route | Continuous result | Stepped result | Continuous grip mm | Stepped grip mm |
| --- | --- | --- | --- | --- |
| outdoor-journey | 8/8, 84.9 s / 5007 frames | 8/8, 86.4 s / 5097 frames | 0.0 / 55.7 | 251.7 / 119.9 |
| outdoor-defence | 3/3, 9.8 s / 568 frames | 3/3, 9.8 s / 568 frames | 0.0 / 17.6 | 46.2 / 108.3 |
| outdoor-recovery | 4/4, 2.6 s / 142 frames | 4/4, 2.6 s / 139 frames | 0.0 / 0.0 | 0.0 / 0.0 |
| outdoor-focus | 5/5, 26.6 s / 1537 frames | 5/5, 25.4 s / 1458 frames | 0.0 / 17.6 | 152.8 / 106.4 |
| outdoor-sprint | 5/5, 6.8 s / 396 frames | 5/5, 6.8 s / 392 frames | 0.0 / 0.0 | 0.0 / 0.0 |
| outdoor-lunge | 4/4, 10.3 s / 595 frames | 4/4, 10.4 s / 593 frames | 0.0 / 17.6 | 237.8 / 110.1 |
| outdoor-shortcut | 8/8, 76.7 s / 4528 frames | 8/8, 76.7 s / 4521 frames | 0.0 / 17.6 | 165.1 / 85.1 |

## Visual gate — failed; dependent sprite stages paused

The strict `naturalGripGatePassed` diagnostic uses the existing focused grip-test tolerance of 1 mm. It is separate from `Summary.passed`, which covers the route. The control itself reports up to **55.7 mm left-hand residual** in a hit pose, so that absolute diagnostic is not evidence that every failure is new. Its exact baseline cause is not established here. Control right-hand residual stays below 0.000001 m.

The candidate adds a substantial right-hand separation: **0.25165394 m** on the enabled enemy during the journey thrust, trace time 19.764942 s, sampled pose 0.5527772 / revision 285. Actual body/weapon yaw are both 1.8586516 rad; drawn body yaw is 1.5707961 rad. Hero left-hand residual reaches **0.119851165 m** in the same route. These are actual stage diagnostics with their CSV maxima independently checked, rather than an unqualified extrapolation from isolated pose probes.

The stepped journey records 3,964 held base-pose intervals and 1,132 changed intervals. Every held revision retains its sampled time, and 2,584 held intervals still move the actor in world space. State/phase/reaction refreshes can occur between 12 Hz ticks. Eight drawn headings are measured from actual entities; the hero’s maximum sector deviation is about 22.5°. Route success therefore is not a missing presenter accidentally passing the test.

**Do not adopt snapped 3D facing or start dependent P1/P2 work on this result.** No arm stretching, weapon/contact retuning, collider enlargement or asset edits conceal it. This does not establish that sprites with baked equipment fail; that is a different contact approximation. The next recommendation is to isolate pose stepping from heading snapping in a revised small comparison, then agree the contact/readability treatment with Claude and the maintainer. No further variant is implemented here.

## Captured comparison

The original full Simulator JPEGs below are copied unchanged from corresponding route marks. The observation panel identifies the actual style. The runs are adaptive and screenshots asynchronous; these are matching conditions and events, not pixel-identical poses/timestamps.

| Continuous 3D | Eight drawn headings / held base poses |
| --- | --- |
| ![Continuous control in workshop](images/continuous-first-room.jpg) | ![Stepped mannequin in workshop](images/stepped-first-room.jpg) |
| ![Continuous upstairs](images/continuous-upstairs.jpg) | ![Stepped upstairs](images/stepped-upstairs.jpg) |
| ![Continuous cellar](images/continuous-cellar.jpg) | ![Stepped cellar](images/stepped-cellar.jpg) |

These 2622×1206 captures imply a calibrated upright 1.85 m figure of about 121.9 px at this viewport and camera. That is the existing projection contract’s expected span, not a measured phone render scale or sprite registration result. Full movies, traces, source/log fingerprints and original marked frames remain private review evidence. Short equal-crop movie excerpts accompany the maintainer handoff; they enlarge the same central region of both recordings for readability and are not new art.

## Reproduce and review

These historical commands require the tooling preserved at [checkpoint `fe92800`](https://github.com/RonildoBraga/lauder/tree/fe92800895f0b20a91addb6d6afd0f616c75c44b); the current CLI no longer accepts `--visual-style`. Measurements remain attributed to the frozen source above, not to that later checkpoint.

```sh
./scripts/check
./apple/scripts/play --visual-style continuous
./apple/scripts/play --visual-style stepped
./apple/scripts/playtest --visual-style continuous --output .local/p0/continuous
./apple/scripts/playtest --visual-style stepped --output .local/p0/stepped
```

At the measured checkpoint, the visual-style CLI fixed 35° orthographic framing and rejected conflicting camera options. Release ignored that preference and kept the continuous default. These are historical mode semantics; [ADR 0038](../../decisions/0038-sprite-only-presentation.md) defines current rendering.

`enabled` means the entity is enabled in the hierarchy, not that raster pixels pass every occluder. Inspected captures establish representative actual appearance; trace/summary agreement and native tests establish their own narrower claims. All 12 runtime-selected clips occur across the routes (the packaged `jog` clip is not selected by the current presenter), but that does not exhaust every continuously composed pose or satisfy future sprite coverage, 2 px registration, texture-residency, phone performance or artistic acceptance gates. No phone operation, TestFlight release or merge occurred. Build 52 remains the shipped control.

Claude’s independent implementation/evidence review is requested on PR #283 and issue #278; a request is not completed review. The proposal’s review and the independent static/evidence audits are recorded separately from it.
