# Mannequin sprite pipeline and phone preview

P1 is merged in [PR #298](https://github.com/RonildoBraga/lauder/pull/298); [#279](https://github.com/RonildoBraga/lauder/issues/279) is closed with its evidence. On 30 November 2026 the maintainer chose sprites and assigned a phone/TestFlight preview. The review-branch Release preparation uses these images for the hero plus baked sword/shield; enemies/world remain 3D. Main and available build 54 remain 3D. Debug retains its 3D control/calibration. [The plan](../docs/prototype-plan.md#sprite-phone-preview--preparation) tracks pending verification/delivery under [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281); no new delivery or measured phone acceptance is claimed.

## Ownership and regeneration

Editable rig/Actions remain in [Blender](../blender/animations/mannequin/README.md). The [recipe](mannequin.json) selects the saved mannequin and checked pose export. The offline Swift sampler compiles with the actual pose/rule sources, reusing `sample`, `actionTime`, `world`, `ground`, `fitArm` and `DuelAction` blade geometry. It assembles the current hero's rigid proxies and separate sword/shield. The bounded Figure constants are transcribed into the recipe. Hosted `BakeAssemblyTests` compare all 208 samples with the actual 3D Stage: bone/socket landmarks and transforms, proxy transforms/sizes/materials, and separate sword/shield parts. These semantic checks keep unrelated app edits from requiring a Blender rebake; actual sprite-card raster/depth validation remains P2.

A fresh headless Blender process loads the saved proxy meshes, verifies dimensions/dependencies and applies those resolved transforms. It never saves the source or modifies the open artist session. ROOT horizontal translation is removed before grounding/arm fitting, retaining vertical pose motion; rules remain the sole owner of travel and lunge displacement.

Use the existing local Swift compiler and Blender 5.3.0. No package installation is required:

```sh
python3 -I -B sprites/scripts/export.py --publish
```

An optional `--blender /path/to/Blender` selects the executable. `--sample-only` checks assembled bounds/packing before rendering. `--tier 256` creates an ignored quality comparison and cannot publish. Intermediates stay under `.local/sprites/`; every run uses a fresh directory. Generated runtime pages and the manifest have one canonical location, [apple/sources/content/sprites](../apple/sources/content/sprites). No raw frame/Blender source is copied into app resources.

Normal checks use Python only:

```sh
python3 -I -B sprites/scripts/validate.py
python3 -I -B sprites/scripts/test-validate.py
./scripts/check
```

They validate committed outputs without Blender/GPU/Swift compilation. Existing preflight/contracts enumerate PNG payloads and manifest page references. Both app configurations disable PNG compression and text stripping so Xcode preserves the validated encoded payload; the native Bundle test checks its SHA and dimensions. The full shared check remains responsible for app building/tests. Per-stage review and source-bound evidence remain required.

## Capture contract

The supported set is **208 frames**: eight idle stills; eight headings × twelve run samples; and eight headings × thirteen slash poses. Normal 2.8 m/s travel currently selects `run`, so the locomotion pilot uses that clip. `walk`, focused backward/strafe, Guard, reactions, other attacks and death remain explicitly unsupported in the recipe/manifest. The phone preview labels run approximations for unbaked locomotion and diagnostic idle pictures for Guard, Dodge and other unbaked actions; Dodge does not select slash. This small set is not full combat coverage.

Direction 0 faces the viewer at actor yaw −135°. Subsequent headings advance 45°, through −90°, −45°, 0°, 45°, 90°, 135°, 180°. Actor forward is runtime−Z, +Y is up and units are metres. The existing exporter maps Blender `(x,y,z)` to runtime `(-x,z,y)`; capture left-multiplies the complete runtime world matrix by that conversion's inverse, preserving the original mesh-local axes.

The camera stays orthographic at 35° downward pitch / 45° yaw. Scale is **128 / (1.85×cos35°) =84.464404 pixels per projected metre** for the runtime tier.128 is a reference upright segment's projected height, not a measured phone render resolution or a per-pose fit. The256 comparison doubles scale. World-fixed key/fill directions match Stage; initial Blender SUN energies 3.4/1.2 preserve the 3400:1200 ratio. These are declared Blender units, not a lux conversion or measured RealityKit colour match. Standard/sRGB/exposure 0/gamma 1, transparent straight RGBA8, no DOF/motion blur/shadows and fixed antialias samples are explicit. P2 must calibrate colour once against the actual 3D control.

Each **clip+heading** has one union canvas over every pose, with common pixels/world and projected ground origin. Its size/pivot stays fixed as animation progresses. Every frame records its integer page rectangle `[x, y, width, height]` and top-left pixel pivot relative to that cell; alpha bounds use exclusive right/bottom limits; heading or clip transitions use that pivot rather than recentering the actor. There is no per-frame trim, zoom, recenter or atlas rotation. Numeric capture projection is checked independently of the later card/mesh registration gate.

This refines the earlier one-canvas-across-all-headings proposal. Actual assembled weapon bounds made that arrangement require **51,214,656 RGBA8 page bytes** at 128, exceeding 32 MiB before any render. The [documented packing disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) preserves all 208 samples, resolution, scale and the budget using 24 fixed group canvases. The actual published pages total **27,019,264 RGBA8 bytes / 25.77 MiB**; actual payload checks and captures belong in the [P1 evidence record](../docs/reviews/p1-sprite-bake.md). This is allocation arithmetic, not measured GPU residency. Potential decoded CPU copies are reported separately; the256 comparison is not a second runtime appearance.

Slash references include progress 0, .25, .5, .75, 1 for every authoritative phase. Windup 1/active 0 share sample 4; active 1/recovery 0 share sample 8. All fifteen phase references resolve to thirteen physical poses. The sampler maps through checked authored markers while the current `DuelAction` supplies blade angle. Run samples cover cycle positions 0..<1; playback progress remains displacement-owned.

## Metadata and gates

The manifest separates strict `inputs` (saved sources, checked poses, recipe and capture helpers) from historical `codeProvenance` (the app/authoring context at capture). Both sets stay frozen during a fresh capture. Normal validation requires exact pixel-input hashes; unrelated navigation or presentation comments can change without rebaking. Hosted assembly tests independently reject semantic geometry, equipment, pose or material drift, including mutations. Historical code hashes are retained as context rather than compared with every current app file. It records Blender/build/Swift versions, camera/axes/scale, world lighting/colour/alpha, dimensions/hashes, phase/loop samples and explicit unsupported states. Only compact ground/root/foot-joint/hand/grip/hilt/tip landmarks enter runtime metadata; full box transforms remain private intermediates. Foot-joint markers are not lowest silhouette corners: actual mesh corners supply bounds/grounding checks.

Offline mutations cover PNG signature/CRC/full bounded decoding and all five row filters, missing/LFS images, page hashes/dimensions/overlap, missing directions, per-heading canvas/pivot stability, recomputed projected landmarks, source drift, nonfinite/root motion, authored phase times and shared boundary aliases. Padding/transparent RGB bleed supports the no-mip candidate; black/white captures expose edge errors. Actual material filtering, compression, loaded residency, colour calibration, partial occlusion and weapon/contact honesty remain P2 gates. The [original P2 result](../docs/reviews/p2-sprite-presenter.md) reports failed floor/weapon depth and unaccepted colour matching. The maintainer subsequently assigned a bounded phone preview despite those disclosed limits; this does not relabel failed gates as passed. Preserve the Debug 3D control and report ordinary-play/phone limitations explicitly. No shader system, depth offset or new artwork is assigned.
