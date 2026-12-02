# P0 follow-up — stepped travel with continuous facing

Assigned in [#278](https://github.com/RonildoBraga/lauder/issues/278), following the [original snapped comparison](../p0-visual-comparison/README.md). This uses the same mannequin and house, selected orthographic 35° / 45° camera, lighting and materials. No sprite or new artwork is introduced.

`held` keeps continuous body facing and weapon aim, with idle and locomotion base poses held at 12 Hz. Attacks, Guard, Dodge and hit/stagger reactions remain continuously sampled. Ordinary approach/strafe/retreat can therefore be stepped inside encounters too. Immediate state changes, accumulated gait distance, live grips/white hit flash and Pause/Retry/Restart ownership remain shared. The original `stepped` snap-plus-hold mode is retained for Debug history.

An all-pose-hold probe with zero heading offset still showed about 0.280 m right-hand separation during a thrust: a held shoulder could not reach the current continuous weapon hilt. The continuous-action refinement avoids changing natural bone lengths or weapon/contact geometry. That probe is a design constraint, not evidence that the current refined variant passed.

The maintainer also assigned phone delivery. This branch’s Release default selects `held`; Debug accepts `--visual-style continuous|stepped|held`. Pause labels the actual world style as “Motion preview: stepped travel, smooth actions”. The authorised delivery is an internal TestFlight preview from reviewed, checked source; main and the prior build remain preserved.

## Verified result and internal TestFlight delivery

Frozen application/test/tooling/archive source: **6fa555b381b3668236a8f27f04066e49b373f9c9**, [PR #284](https://github.com/RonildoBraga/lauder/pull/284). Version **0.1.0 (53)** is available to the existing Lauder internal TestFlight testers. Apple readback at **29 November 2026, 17:13 AEDT** confirms **COMPLETE**, zero upload errors, **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING** and the exact build in every original intended internal group. Group/tester sets are unchanged. Exact **en-AU** notes and their actual localization-to-build relationship are verified. Open **TestFlight → Lauder → Update**.

The full standard check passes on the frozen source and is bound to the archive by its source/tree/branch receipt and check-log digest. [Exact-source Check 272](https://github.com/RonildoBraga/lauder/actions/runs/46231279970) and its actual project-validation step pass. Independent static and hosted source reviews found no blocker. Release pre/post artifact audits pass **223 / 392** assertions, with independent pre/post audits of **224 / 393**; they verify signing/profile authority and expiry, executable/dSYM identity, expected mannequin/sound provenance, Release mode and the unchanged full archive fingerprint. Private archives, symbols, API readbacks, logs and recordings remain preserved. No key contents or JWTs are published.

All **14/14** actual rendered routes pass their regression assertions. The table gives route steps, observed time/frames and maximum enabled-actor grip residuals. These are adaptive runs, not an identical-time speed or difficulty comparison. Native paired ordinary-input tests prove identical rules/camera/root through all floors and actual Retry, and exact action/Guard/reaction pelvis/spine/hand samples and grip residuals against the control.

| Route | Continuous | Held travel | Right gap, both | Left gap, both |
| --- | --- | --- | --- | --- |
| outdoor-journey | 8/8, 85.5 s / 5036 frames | 8/8, 87.3 s / 5132 frames | <0.001 mm | 55.7 mm |
| outdoor-defence | 3/3, 9.9 s / 566 frames | 3/3, 9.9 s / 568 frames | <0.001 mm | 17.6 mm |
| outdoor-recovery | 4/4, 2.6 s / 142 frames | 4/4, 2.6 s / 142 frames | <0.001 mm | 0.0 mm |
| outdoor-focus | 5/5, 23.1 s / 1333 frames | 5/5, 26.6 s / 1537 frames | <0.001 mm | 17.6 mm |
| outdoor-sprint | 5/5, 6.8 s / 393 frames | 5/5, 6.8 s / 394 frames | <0.001 mm | 0.0 mm |
| outdoor-lunge | 4/4, 10.3 s / 592 frames | 4/4, 10.3 s / 593 frames | <0.001 mm | 17.6 mm |
| outdoor-shortcut | 8/8, 76.7 s / 4528 frames | 8/8, 76.7 s / 4522 frames | <0.001 mm | 17.6 mm |


The new comparison passes **contact parity**, not a claim that every grip is perfect. The prior 251.7 mm weapon-hand separation is absent; both modes remain below 0.001 mm at that hand. The inherited left-hand residual is exactly equal by route, up to 55.7 mm; its precise cause is unresolved. The strict absolute 1 mm diagnostic still reports false in five routes per mode and has not been weakened or hidden.

Actual diagnostics verify continuous drawn/body facing for both actors. The held arm has **7,360 eligible hero held intervals** and **5,451 changed intervals**; all sampled holds retain their clip/time. Across both actors, 8,592 consecutive held pairs preserve the selected sample, while world movement can continue. Every one of 3,626 consecutive enabled enemy-action pairs refreshes the base pose. Both modes cover all 12 runtime-selected clips (packaged `jog` is not selected). Both shortcut runs visit ground/upper/cellar (−3 m to +3 m), suffer an actual death/Retry, retain the door, recover supplies and return at 100 health without kills or consumed medicine. Every observed wind-up has a cue: control 33/33, held 35/35.

Independent source and complete CSV review found no additional blocker. Source, outcomes, live action sampling and actual mode are separately verified; `enabled` is hierarchy state, not raster-visibility proof. This does not establish sprite registration/residency, phone performance or artistic acceptance. The delivered phone build still needs the maintainer’s physical feedback.

## Original captured comparison

The full Simulator JPEGs are copied unchanged from the corresponding marks, under the project’s MIT licence; each is below 1 MiB and remains in ordinary Git. Runs and screenshots are asynchronous, so compare conditions and events rather than identical poses/timestamps. Full movies/traces remain private. The handoff’s short movement movie uses equal enlarged crops at normal playback speed, continuous on the left and held travel on the right.

| Continuous | Held travel / continuous facing |
| --- | --- |
| ![Continuous workshop](images/continuous-first-room.jpg) | ![Held-travel workshop](images/held-first-room.jpg) |
| ![Continuous upstairs](images/continuous-upstairs.jpg) | ![Held-travel upstairs](images/held-upstairs.jpg) |
| ![Continuous cellar](images/continuous-cellar.jpg) | ![Held-travel cellar](images/held-cellar.jpg) |

## Actual Release mode proof

A separate **Release** Simulator build was installed and launched without Debug arguments. Device Hub’s actual Pause accessibility tree and inspected frame display **Lauder 0.1.0 (53)** and **“Motion preview: stepped travel, smooth actions”**, derived from the actual world style. Touch selection/Pause and landscape presentation were observed. The signed executable contains that caption and excludes the Debug launch/runner tokens. This proves the delivered mode is more than a Debug-only option; it does not prove phone installation or physical input quality.

![Actual Release build and mode in Pause](images/release-build53-pause.jpg)

## Review and scope

Codex checked #283, linked #277/#278 discussions and open `review-finding` issues before editing and rechecked before upload: no new Claude P0 response or labelled finding was present. The earlier proposal recommendations remain addressed. Claude’s fresh implementation/evidence review is requested on #284; no approval is inferred from silence. The independent and hosted reviews above are separate from Claude.

This is an explicitly assigned internal TestFlight preview. Main and the stack remain unmerged; build 52 remains the prior control. P1/P2 stay paused while the simpler alternative is evaluated. No sprite pipeline, new artwork, tester invitation, public App Store submission, pricing change or app uninstall occurred. This later documentation record changes no application, tests, tools or resources relative to the frozen release source.

## Reproduce

These historical commands require the tooling preserved at [checkpoint `fe92800`](https://github.com/RonildoBraga/lauder/tree/fe92800895f0b20a91addb6d6afd0f616c75c44b); the current CLI no longer accepts `--visual-style`. The original build-53 measurements and delivery remain bound to the source above.

```sh
./scripts/check
./apple/scripts/play --visual-style continuous
./apple/scripts/play --visual-style held
./apple/scripts/playtest --visual-style continuous --output .local/pose-only/continuous
./apple/scripts/playtest --visual-style held --output .local/pose-only/held
```

At that checkpoint, the visual-style CLI froze the agreed camera and rejected conflicting camera options. The [original capture contract](../p0-visual-comparison/capture-contract.md) records its coordinates, scale and pixel-footprint; its Debug-only/continuous-Release description belongs to the original experiment. [ADR 0038](../../decisions/0038-sprite-only-presentation.md) and the [current pipeline](../../sprite-asset-pipeline.md) own today's rendering and limits.
