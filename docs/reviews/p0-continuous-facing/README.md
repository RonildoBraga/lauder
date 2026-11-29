# P0 follow-up — stepped travel with continuous facing

Assigned in [#278](https://github.com/RonildoBraga/lauder/issues/278), following the [original snapped comparison](../p0-visual-comparison/README.md). This uses the same mannequin and house, selected orthographic 35° / 45° camera, lighting and materials. No sprite or new artwork is introduced.

`held` keeps continuous body facing and weapon aim, with idle and locomotion base poses held at 12 Hz. Attacks, Guard, Dodge and hit/stagger reactions remain continuously sampled. Ordinary approach/strafe/retreat can therefore be stepped inside encounters too. Immediate state changes, accumulated gait distance, live grips/white hit flash and Pause/Retry/Restart ownership remain shared. The original `stepped` snap-plus-hold mode is retained for Debug history.

An all-pose-hold probe with zero heading offset still showed about 0.280 m right-hand separation during a thrust: a held shoulder could not reach the current continuous weapon hilt. The continuous-action refinement avoids changing natural bone lengths or weapon/contact geometry. That probe is a design constraint, not evidence that the current refined variant passed.

The maintainer also assigned phone delivery. This branch’s Release default selects `held`; Debug accepts `--visual-style continuous|stepped|held`. Pause labels the actual world style as “Motion preview: stepped travel, smooth actions”. The authorised delivery is an internal TestFlight preview from reviewed, checked source; main and the prior build remain preserved.

## Verification status

Source, Simulator results, review and Apple availability are being verified. No new success is claimed by this initial record. The standard check, paired rule/camera/joint tests, both-mode rendered routes, original captures, exact release source, signing and unchanged-tester Apple readback will be recorded separately. Physical phone controls, sustained performance and aesthetic acceptance still require the maintainer’s feedback.

## Reproduce

```sh
./scripts/check
./apple/scripts/play --visual-style continuous
./apple/scripts/play --visual-style held
./apple/scripts/playtest --visual-style continuous --output .local/pose-only/continuous
./apple/scripts/playtest --visual-style held --output .local/pose-only/held
```

The visual-style CLI freezes the agreed camera and rejects conflicting camera options. The [original capture contract](../p0-visual-comparison/capture-contract.md) still supplies coordinates, scale, pixel-footprint and future sprite limits; its Debug-only/continuous-Release description applies to the original experiment, not this explicitly assigned phone preview.
