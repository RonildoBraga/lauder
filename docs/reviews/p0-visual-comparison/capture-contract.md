# P0 capture and registration contract

This records the existing house/mannequin comparison assigned in [#278](https://github.com/RonildoBraga/lauder/issues/278), after [Claude's proposal review](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813). The [proposal](../../research/hybrid-sprite-rendering-proposal.md) and [ADR 0025](../../decisions/0025-hybrid-sprite-experiment.md) own stage scope and decisions. This contract specifies reproducible coordinates and comparison conditions; it is not evidence that a later sprite presenter passes them.

## Fixed P0 comparison

Use the existing house, mannequin, materials, palette, exposure and lights in both arms. Freeze the existing **orthographic 35° downward pitch / 45° camera yaw**. Keep the full viewport and compare corresponding route events; asynchronous screenshot timestamps alone do not guarantee matching poses.

- **Continuous:** the existing continuous drawn facing and pose sampling.
- **Stepped:** eight drawn facing headings, with a base pose held for 1/12 s. Accepted action phase/clip changes, Guard, reaction and death transitions must refresh promptly rather than waiting through an obsolete held state.
- **Continuous exceptions:** authoritative body position/facing, sword/shield props, arm fitting to their live grips, hit flash, camera follow/Focus/elevation and gameplay clocks. Distance/gait tracking continues every frame, even when the base pose is held. The mannequin-only facing wrapper rotates relative to the continuous actor parent; it must not rotate the collider or weapon/contact basis. Pause freezes presentation; Retry/Restart clear cached motion baselines.

These exceptions deliberately keep equipment/contact honest while testing stepped body motion. They are also a review gate: if a snapped torso makes the live grips unreachable at natural arm lengths, do not hide the discrepancy by stretching arms, moving the weapon independently of contact, or changing damage rules. A passing route alone cannot establish pose/grip acceptance.

The control currently authors no dynamic or grounding shadow. P0 adds no blob, shadow proxy, normal pass, sprite, new shading or artwork. [DuelStage](../../../apple/sources/world/DuelStage.swift) retains its world-fixed key at `(3, 8, 5)`, intensity `3400`, and fill at `(-5, 4, -2)`, intensity `1200`, both looking at the origin. Keep these directions fixed while an actor turns; a future bake must not attach them to the actor.

## Camera basis, units and projection

Runtime coordinates are metres with **+Y up**. The existing [WorldCamera](../../../apple/sources/world/WorldCamera.swift) offset at 35° is:

```text
eye - target = (20.489737, 20.289818, 20.489737)
forward = normalize(target - eye) = (-0.579227971, -0.573576425, -0.579227971)
right   = normalize(cross(forward, +Y)) = (0.707106781, 0, -0.707106781)
up      = cross(right, forward) = (-0.405579780, 0.819152052, -0.405579780)
full vertical span H = 14.998108857 m
RealityKit OrthographicCameraComponent.scale = H / 2 = 7.499054428 m
```

The rounded offset supplies the actual basis; 35° is its intended pitch. `.scaleDirection = .vertical`. [CameraRig](../../../apple/sources/world/CameraRig.swift) translates eye and target together while following the hero, or the focused pair's midpoint, with target height `elevation + 0.85 m`. It changes neither orientation nor orthographic size. Retry/Restart snap the rig to the checkpoint instead of retaining follow history.

[CameraProjection](../../../apple/sources/world/CameraProjection.swift) returns normalised viewport coordinates, **+X right / +Y down**, without clamping offscreen results. For viewport width `W`, height `V`, aspect `a = W/V`, and world point `p`:

```text
screenX = 0.5 + dot(p - eye, right) / (H * a)
screenY = 0.5 - dot(p - eye, up) / H
pixels per projected metre = V / H
```

Use the actual captured image/render viewport dimensions, excluding any surrounding Simulator/device chrome. A theoretical upright 1.85 m vertical segment occupies `1.85 * cos(35°) * V/H`, approximately **10.1041492% of viewport height**. This is a projection reference, not the mannequin's guaranteed bounding height in a bent/running pose. Do not infer phone GPU render scale from nominal display resolution. No phone footprint, texture residency or sustained performance is measured by this P0 contract.

## Actor and Blender conventions

The unturned actor faces runtime **−Z**. [Movement](../../../apple/sources/world/Movement.swift) uses:

```text
yaw(directionXZ) = atan2(-direction.x, -direction.z)
facing(yaw) = (-sin(yaw), -cos(yaw)) in world XZ
```

The camera lies towards ground `(+X, +Z)`, so the actor's front view towards the viewer is **yaw −135° (−3π/4)**. This is different from the camera's +45° ground yaw. Direction numbers below start with that actor front view and advance by +45° actor yaw; they do not quantise movement or combat aim.

| Direction | Actor yaw | World-facing XZ |
| --- | --- | --- |
| 0, front towards viewer | −135° | `(+√½, +√½)` |
| 1 | −90° | `(+1, 0)` |
| 2 | −45° | `(+√½, −√½)` |
| 3 | 0° | `(0, −1)` |
| 4, rear view | +45° | `(−√½, −√½)` |
| 5 | +90° | `(−1, 0)` |
| 6 | +135° | `(−√½, +√½)` |
| 7 | +180° | `(0, +1)` |

P0 selects `round(yaw / (π/4)) * (π/4)`, with exact half-way values rounded away from zero, then normalises through `atan2(sin(yaw), cos(yaw))`. The maximum drawn-facing deviation is 22.5°; accepted weapon aim remains continuous. Preserve the same heading set in a future bake. Do not mirror headings, which would reverse handed equipment.

The original mannequin Blender scene is **Z-up**. Its existing [exporter](../../../blender/animations/mannequin/export.py) uses this right-handed ROOT conversion, not a generic assumed axis swap:

```text
runtime = C * Blender
C = [ -1  0  0 ]
    [  0  0  1 ]
    [  0  1  0 ]
(x, y, z)Blender -> (-x, z, y)runtime
```

The export applies `C` only to the root; other joints keep their original bone-local axes. Preserve the source/export metres, scale and root pivot. The existing Blender **review camera and lights** are authoring context and do not match this runtime capture contract; do not reuse them as a sprite-bake recipe.

## Registration and lifecycle gates

The actor ground pivot is `(hero.position.x, heroElevation, hero.position.y)`. [DuelStage](../../../apple/sources/world/DuelStage.swift) puts `duel.hero` there, with continuous `fighter.yaw` and unit scale. Both styles share that parent and camera. Animation can move limbs and apply the existing small visual foot-grounding correction beneath it; there is no per-frame actor scale, recentering or movement correction.

[P0ProjectionTests](../../../apple/tests/P0ProjectionTests.swift) pairs both styles through ordinary inputs on the existing `outdoor-shortcut` route: ground, upper floor, cellar, intermediate stair elevations, Focus, actual death and native Retry. It checks matching fighter/rule state, camera projection and actual actor root/ground-pivot registration. A focused Pause/Resume/native Restart test also checks frozen camera/clock and the release gate. These tests intentionally do **not** compare joint silhouettes or projected bounding rectangles: held poses and drawn headings should differ. Test source is not proof of successful execution; the comparison's results record must report the actual check outcome.

Rendered review must additionally inspect sector changes, moving Guard, reactions/phase boundaries and live grips. Existing route success does not show which base pose or heading appeared, prove natural arm reach, or measure phone performance.

## Later sprite calibration, not implemented in P0

For a future elevated-camera bake, keep one pixels-per-world-metre scale and projected ground origin across all headings/clips. A stable union canvas **per clip** may have different dimensions from another clip, with explicit ground-pivot metadata; never auto-fit/recentre each frame. Bake in place, keeping gameplay displacement authoritative and preserving vertical body motion. Fixed colour/exposure, cutout/depth and any white-flash treatment need their own rendered validation.

The preferred later card is upright through the actor's vertical axis, facing the camera's ground yaw, rather than flat in the camera's view plane. Since the image already contains the 35° foreshortening, its world-Y image mapping requires vertical compensation **`1/cos(35°) ≈ 1.220774589`** to avoid applying that foreshortening twice. Start with zero depth bias. Matching vertical-axis depth does not restore the depth of extended limbs, sword or shield; wall/floor/stair/overlapping-fighter cases remain explicit gates.

The later **within-2-pixel sprite registration** gate needs an actual baked image/card, known viewport dimensions and all eight headings on every floor. P0's matching 3D root pivot and camera do not satisfy that sprite gate. No atlas/card renderer, Blender bake, memory result, phone check or production visual adoption is delivered by this document.
