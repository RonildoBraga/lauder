# P2 sprite presenter comparison

**Status: implementation under validation; no adoption or release.** [Issue #280](https://github.com/RonildoBraga/lauder/issues/280) owns the resumed bounded comparison. The default and Release game remain fully 3D. This record separates source/native checks, selected-frame raster calibration and ordinary rendered gameplay; none substitutes for phone measurements.

## Boundaries

Only the Debug hero, sword and shield become a single upright cutout card. Enemies, house, terrain, warnings and gameplay remain 3D. The card shares two uncompressed, no-mip textures and a unit mesh; frame changes update its UVs/material parameters without image decoding or texture upload. It faces the fixed 45-degree camera yaw, compensates its vertical scale by `1/cos(35°)`, uses the baked pivot/world scale and starts with zero depth bias. Standard UnlitMaterial preserves alpha/depth and disables tone mapping; it receives no dynamic character lighting or shadows.

Frame selection consumes the existing mannequin sample and accepted action phase. Travel retains the existing held-pose clock; contact samples remain phase-driven. Two degrees of visual heading retention prevents demonstrated sector-boundary jitter without steering physics. The hidden 3D reference still samples and fits its equipment, so this pilot makes no CPU or performance saving claim. The normal grip gate remains unchanged and is labelled reference-only in sprite mode.

Idle, run and slash are the bounded baked set. Slow walk, focused back/side movement, Guard, Dodge, reactions and death remain visibly diagnostic approximations, including layered unsupported states whose base clip is otherwise supported. No invisible 3D fallback masks missing coverage. Sparse action pictures and eight drawn directions can differ from the live contact geometry; those errors must be measured separately from selected-frame spatial registration.

Foreground cutaways protect the whole projected alpha rectangle and conservative depth interval, including obstructions between sparse corner rays. This is a visual path, not an enlarged collider. The default 3D protected-point path is retained. Native regression uses an actual house wall intersecting opaque interior pixels that the old five rays missed.

## Source and asset validation

Claude independently confirmed [P1's bake](https://github.com/RonildoBraga/lauder/pull/298#issuecomment-7255177716) and found that unrelated app-source edits unnecessarily invalidated the atlases. Exact pixel inputs now bind saved model/library/pose bytes, the pose transformer, imported geometry helper, recipe and capture tools. Broad rule/layout/assembly, authoring and licence hashes remain capture-time provenance, not requirements to re-bake after a navigation comment. Both categories remain frozen throughout capture; the normal rig-export checks still enforce current authoring provenance.

Hosted tests compare all 208 actual Stage samples against captured landmarks, all 17 proxy local/world transforms, bounds, unit scale, tint/roughness/metallic and weapon/shield assembly. Actual transform, scale, colour and declared-equipment mutations must fail. Bounds checks do not certify every possible future mesh topology; new primitive/geometry changes still require deliberate bake and visual review. Offline tests accept an unrelated layout comment while still rejecting direct pixel-transformer or assembly drift.

The first full check on `b5c563d` passed all offline checks and 257 of 258 native tests, including actual resource loading, pose/appearance parity, cutaways and finite capture handshake. One deliberate flipped-UV diagnostic expected a negative decomposed scale, which RealityKit reported as positive; actual transform and raster handling are being corrected before acceptance. Independent review also found the calibration reference pass hid its authored lights; that capture-only defect is being corrected before recording. Failed checks remain preserved and are not relabelled as passes.

## Actual evidence gates

The finite paused calibration covers idle/run/slash × eight headings × three legal floor roots, plus missing/flipped/stale negative controls. Each fixture captures native RGB reference fiducials with the actual 3D figure, the selected card's white alpha and its house context. The host preserves lossless PNGs, immutable expected frame/page metadata, actual bindings/UVs, viewport/camera, epochs and rule clocks. It uses a fixed symmetric Euclidean 2px neighbourhood without translating or scaling the oracle to fit the sprite. A negative must fail its raster check with the expected reason; metadata alone cannot pass it. All 225 captures and unchanged initial/final rule clocks remain pending.

Ordinary candidate routes separately use shared input and actual gameplay clocks. Their frame trace must contain one actual binding per recorded frame, the loaded-resource header, supported/unsupported state, selected phase/direction and live marker errors. Missing, stale, incomplete or calibration-only traces fail collection. All ten rendered candidate routes, representative depth/occlusion/contact views, colour comparison and measured error summaries remain pending.

Physical controls, sustained phone pacing, actual GPU allocation/residency, aesthetic acceptance and production adoption are not established by this comparison. [P3 #281](https://github.com/RonildoBraga/lauder/issues/281) remains a separate gate. Logical texel byte arithmetic and Simulator timing are not phone-performance evidence.
