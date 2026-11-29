# P2 sprite presenter comparison

**Result: selected-frame registration and colour restoration pass; the zero-bias single-plane candidate fails depth/adoption.** [PR #299](https://github.com/RonildoBraga/lauder/pull/299) / [issue #280](https://github.com/RonildoBraga/lauder/issues/280) preserve the bounded Debug comparison. The default and Release game remain 3D. Further depth work needs a new agreed direction; no P3 adoption, production artwork or TestFlight delivery is established here.

## Implemented boundary

Only the Debug hero, sword and shield become a card. Enemies, house, warnings and gameplay stay 3D. The upright quad faces the fixed 45-degree yaw, compensates height by `1/cos(35°)`, uses the baked pivot/world scale and has zero depth bias. It consumes the existing mannequin sample and accepted action phase, with visual-only heading retention. No collision, contact, input or gameplay-clock change is made.

Two cached render entities retain separate RGB and white-silhouette sampling states; exactly one is visible, or none for the missing control. They share the same two texture pages and cached normal/reflected quads. This avoids the observed white-to-colour reversion on a single renderable; fresh material construction and whole ModelComponent replacement alone did not fix that real rendering failure. Binding changes update cached geometry/material parameters, without image decoding or upload. Actual public mesh UV corners and material transforms are recorded: normal raw top-edge V is 1 and bottom-edge V is 0. The original canonical-image oracle, not a getter sign, proves the image orientation.

Idle, run and slash are the supported set. Walk, back/side movement, Guard, Dodge, reactions, death and unsupported layering stay explicitly diagnostic, with no hidden 3D fallback. The hidden 3D reference continues sampling and grip fitting; its unchanged grip gate is reference-only in sprite mode. This pilot makes no CPU or performance-saving claim. Unlit cards disable tone mapping and receive no dynamic character lighting or shadows.

## Source-bound checks and capture

On clean `1c30b46f21e8584ac4ef09de9cbc03b8e52824cc`, the full shared check passes (**121.040 seconds native**), including all ten headless input routes. The native suite verifies current Stage pose/equipment markers and proxy appearance at all 208 captured samples, heading retention, shared resources, cache identities, actual UV bindings and the finite capture handshake. Offline checks pass 21 image/metadata, 14 host/raster and 10 recorder tests, plus the shared contracts and release-tool tests. These are not ten rendered sprite gameplay routes.

The actual lossless calibration completes at **12:26:42 UTC on 29 November 2026** with 225 PNGs: 72 positive fixtures (three clips × eight headings × three legal floors), plus missing/flipped/stale controls, each captured as reference fiducials, white alpha and house context. Initial and final rule clocks are both exactly 0. These are paused selected-frame fixtures, not simulated travel or successful combat.

All 72 positives have zero pixels outside the fixed **2 px symmetric Euclidean** registration neighbourhood. No translation, scale or exposure is fitted to the sprite. The missing control has zero actual pixels; the flipped control has 2,136 pixels outside tolerance and the stale control 649. All three are rejected by their actual raster results. At 32 fixed opaque head samples, normal colour returns after the white pass with 32/32 source-atlas matches and zero white samples. That sanity gate is separate from matching the 3D control's lighting.

Independent review verifies 116 source files against the captured Git/LFS bytes, the owner/result binding, preserved app/main/Debug/preview-dylib hashes and recorded installation readback, all 225 screenshot hashes and successful commands, ordered epochs, canonical frame/page reports and 72+3 coverage. It inspects 18 actual images spanning every heading, clip and floor. Later native checks replace the live Simulator container; its present contents are not used to claim what was installed during capture. Full private logs, original PNGs, ready packets, negative controls and earlier failed runs remain preserved.

Actual loaded facts are two RGBA8-sRGB pages, one mip each, 2024×1928 and 1992×1432, with 27,019,264 logical texel bytes. Allocation and GPU residency remain unmeasured. Encoded PNG sizes and Simulator timing are not phone-memory or performance evidence.

## Failed depth gate

A valid screen projection does not restore body volume. **200/208 frames** contain alpha≥128 pixel centres that the upright card places below the root floor. Even fully opaque pixels need up to 0.643 m of view-ray bias to clear the floor; this is not an antialias fringe.

| Clip | Frames | Conservative floor penetration, median / max | Required view-ray bias, median / max |
| --- | ---: | ---: | ---: |
| Idle | 8 | 0.130 / 0.231 m | 0.227 / 0.403 m |
| Run | 96 | 0.159 / 0.405 m | 0.277 / 0.706 m |
| Slash | 104 | 0.130 / 0.231 m | 0.227 / 0.403 m |

The worst bound needs a 0.706 m shift toward the camera, moving the card 0.405 m upward and 0.578 m horizontally while preserving screen placement. That is substantial beside the 0.38 m body radius and could misorder walls, railings or nearby enemies. A fixed shift also cannot restore weapon volume: source blade-tip depth offsets span −2.197…+2.197 m across headings. No large offset, collider change or shader framework is added to hide this failure.

The following upper-floor 200×200 crops use the same native ImageIO sRGB decoder as the probe. They are not scaled or retouched; re-encoded RGBA bytes match the decoder output exactly, and ancillary screenshot metadata is excluded. Original full captures remain private. These views use the same selected run/slash pose and camera. References include diagnostic RGB markers against the cleared background; card views include the house. The lower weapon/foot silhouette is clipped by the 3D floor. These upper-floor cases establish the problem independently of the cellar lab-prop limitation below.

| Selected pose | Actual 3D reference | Card in the 3D house |
| --- | --- | --- |
| Run cycle 0.5, heading 0 | ![3D run reference](p2-sprite-presenter/run-reference.png) | ![Run card with floor clipping](p2-sprite-presenter/run-card.png) |
| Slash active 0.5, heading 0 | ![3D slash reference](p2-sprite-presenter/slash-reference.png) | ![Slash card with floor clipping](p2-sprite-presenter/slash-card.png) |

## Other unaccepted gates

At the 32 fixed head pixels, actual 3D reference median RGB is [90,193,201] versus sprite [73,158,165], with maximum encoded-channel difference 37. No exposure correction is applied. Source-atlas colour restoration passes; the renderer-to-renderer colour match and artistic acceptance do not.

Cellar calibration context also restores a ground-doorway bar that normal gameplay hides. This is a separate lab visibility omission, not inherent paper depth; do not use it as depth evidence. The upper-floor views above have no such confound. Future expanded calibration should reuse normal doorway-level visibility before claiming complete context parity.

Ordinary sprite gameplay recordings, arbitrary-angle weapon/contact readability, unsupported composed states, full stair travel/occlusion, physical controls, sustained phone pacing and actual GPU allocation/residency remain unaccepted. The experiment stops at the failed depth gate; static calibration and native rule routes are not substituted for those gates. [P3 #281](https://github.com/RonildoBraga/lauder/issues/281) does not advance. The existing 3D control is retained while the maintainer considers whether further depth research is worthwhile.

## Reusable outcome

The headless bake, canonical pages, source/pixel provenance and actual-Stage semantic checks remain useful independently of this candidate. Claude's broad-fingerprint finding is extracted into a focused follow-up so unrelated navigation comments no longer require Blender, without carrying the experimental renderer into the default app. Exact pixel inputs and capture-time code provenance remain distinct; geometry bounds do not certify arbitrary future mesh topology.
