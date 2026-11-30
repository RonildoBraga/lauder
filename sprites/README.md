# Mannequin sprite pipeline and phone preview

The current hero payload is schema 2: **416 frames on three pages**, covering idle, walk, run, slash, held Guard and Dodge across eight headings. Capture-matched depth geometry uses the same 21 body/equipment boxes as the capture. Only the hero and baked sword/shield use these pictures; enemies and environment geometry remain 3D. The [current plan](../docs/prototype-plan.md) owns branch, phone-preview and review status.

The [depth/motion report](../docs/reviews/sprite-depth-and-motion.md) and [ADR 0026](../docs/decisions/0026-capture-matched-sprite-depth.md) retain validation and limits. Earlier bake, flat-card failures and build55 delivery remain in [history](../docs/history/README.md). Do not treat those older “pending” states as current instructions. [#280](https://github.com/RonildoBraga/lauder/issues/280), [#281](https://github.com/RonildoBraga/lauder/issues/281) and [#304](https://github.com/RonildoBraga/lauder/issues/304) retain composition, terrain, colour and physical-performance questions. Successful general phone feedback does not settle every visual or performance gate.

## Ownership and regeneration

Editable rig/Actions remain in [Blender](../blender/animations/mannequin/README.md). The [recipe](mannequin.json) selects the saved mannequin and checked pose export. The offline Swift sampler compiles with the actual pose/rule sources, reusing `sample`, `actionTime`, `world`, `ground`, `fitArm` and `DuelAction` blade geometry. It assembles the current hero's rigid proxies and separate sword/shield. The bounded Figure constants are transcribed into the recipe. Hosted `BakeAssemblyTests` compare the candidate's 416 samples with the actual Stage: bone/socket landmarks and transforms, proxy transforms/sizes/materials, and separate equipment. Guard uses the braced pose, fixed shield centre and actual fitted sockets. These semantic checks keep unrelated app edits from requiring a Blender rebake; actual rendered depth/contact remains a separate gate.

A fresh headless Blender process loads the saved proxy meshes, verifies dimensions/dependencies and applies those resolved transforms. It never saves the source or modifies the open artist session. ROOT horizontal translation is removed before grounding/arm fitting, retaining vertical pose motion; rules remain the sole owner of travel and lunge displacement.

Use the existing local Swift compiler and Blender 5.3.0. No package installation is required:

```sh
python3 -I -B sprites/scripts/export.py --publish
```

An optional `--blender /path/to/Blender` selects the executable. `--sample-only` checks assembled bounds and reports uncropped source canvases; it cannot measure transparent crops or final packing without rendering. `--tier 256` creates an ignored quality comparison and cannot publish. Intermediates stay under `.local/sprites/`; every run uses a fresh directory. Generated runtime pages and the manifest have one canonical location, [sprites/atlas](atlas), which the app target references directly. Xcode copies every file in that folder into the app, so it holds nothing else. No raw frame/Blender source is copied into app resources. A failed budget/validation run must not publish or change old provenance to imply a successful new capture.

Normal checks use Python only:

```sh
python3 -I -B sprites/scripts/validate.py
python3 -I -B sprites/scripts/test-validate.py
./scripts/check
```

The two Python commands validate committed outputs without Blender/GPU/Swift compilation. Existing preflight/contracts enumerate PNG payloads and manifest page references. Both app configurations disable PNG compression and text stripping so Xcode preserves the validated encoded payload; the native Bundle test checks its SHA and dimensions. `./scripts/check` additionally compiles the sampler from the recipe's `runtimeSources`, as an export does, so a source missing from that list fails the check rather than the next bake. It then builds the app and runs hosted tests. Per-stage review and source-bound evidence remain required.

## Capture contract

The schema-2 set is **416 frames**, across eight headings:

| Clip | Samples per heading | Meaning |
| --- | ---: | --- |
| idle | 1 | In-place still |
| run | 12 | Displacement-driven sprint cycle |
| slash | 13 | Accepted preparation/contact/recovery samples |
| walk | 12 | Displacement-driven ordinary travel cycle |
| guard | 1 | Held braced pose, fixed shield and fitted arms |
| dodge | 13 | Accepted phase-driven Dodge poses |

Guard is a held pose, not an animated guarded-walk blend. Moving Guard composition remains explicitly diagnostic, as do unbaked backward/strafe, reactions, other attacks and death. Picture selection does not change facing, protection or contact. The delivered build-55 atlas has only idle/run/slash (208 frames); its existing evidence does not validate this expanded candidate.

Direction 0 faces the viewer at actor yaw −135°. Subsequent headings advance 45°, through −90°, −45°, 0°, 45°, 90°, 135°, 180°. Actor forward is runtime−Z, +Y is up and units are metres. The existing exporter maps Blender `(x,y,z)` to runtime `(-x,z,y)`; capture left-multiplies the complete runtime world matrix by that conversion's inverse, preserving the original mesh-local axes.

The camera stays orthographic at 35° downward pitch / 45° yaw. Scale is **128 / (1.85×cos35°) =84.464404 pixels per projected metre** for the runtime tier.128 is a reference upright segment's projected height, not a measured phone render resolution or a per-pose fit. The256 comparison doubles scale. World-fixed key/fill directions match Stage; initial Blender SUN energies 3.4/1.2 preserve the 3400:1200 ratio. These are declared Blender units, not a lux conversion or measured RealityKit colour match. Standard/sRGB/exposure 0/gamma 1, transparent straight RGBA8, no DOF/motion blur/shadows and fixed antialias samples are explicit. P2 must calibrate colour once against the actual 3D control.

Each **clip+heading** renders on one fixed union canvas over every pose, with common pixels/world and projected ground origin. The source canvas and its pivot do not change during a cycle. After rendering, remove only transparent margins for packing. Each frame records `crop=[x,y,width,height]` within that source canvas; `rect` names the packed page rectangle with the same width/height. The cropped pivot equals the source pivot minus the crop origin, and may lie outside the crop. Projected landmarks subtract the same origin. This preserves world registration; it is not a per-frame fit, rescale, recenter or atlas rotation.

Decoded alpha bounds use exclusive right/bottom limits. Expand those bounds by **one transparent packing-border pixel** inside the crop, clamped to the fixed source canvas. Adjacent packed rectangles therefore retain two transparent pixels between opaque silhouettes. Source canvas padding remains 4 pixels, transparent RGB colour bleed remains 2 and runtime mipmaps remain disabled. Validation derives these bounds from actual decoded pixels rather than trusting metadata. Numeric capture projection remains separate from actual mesh/raster registration.

Keep the hard **33,554,432-byte / 32 MiB logical RGBA8 cap** across every runtime page, maximum 2048 pixels per dimension. Page count follows deterministic lossless packing and is not fixed at two. The validated fresh capture retains all 416 frames at unchanged scale in three pages, **33,482,368 bytes / 31.93 MiB**. Every opaque RGBA pixel matches its original rendered source. The +0.63-stop colour correction changes antialiased alpha slightly and moves five lossless crop bounds by one pixel; unchanged source canvases/pivots preserve world registration. [The colour report](../docs/reviews/sprite-colour-calibration.md) records repeatability, controls and the remaining 72,064-byte headroom. The first oversized attempt was not published. Do not remove the guard, lower scale or drop poses to make it pass. Logical page bytes are allocation arithmetic, not measured GPU residency; decoded CPU copies are separate. The 256 comparison is not a second runtime appearance.

Historical [P1 evidence](../docs/reviews/p1-sprite-bake.md) records the earlier 208-frame capture at **27,019,264 bytes / 25.77 MiB**. Its [packing disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) replaced an oversized all-heading union with 24 fixed clip/heading canvases. Those actual results remain history; the current six-state candidate retains fixed rendering canvases while allowing transparent-only packing crops.

Slash and Dodge each reference progress 0, .25, .5, .75, 1 for every authoritative phase. Windup 1/active 0 share sample 4; active 1/recovery 0 share sample 8. Fifteen phase references resolve to thirteen physical poses per action. The sampler maps through checked authored markers while `DuelAction` supplies accepted action geometry. Walk/run samples cover cycle positions 0..<1; playback remains displacement-owned. Guard samples the braced held pose with its shield centre from `equipment.shieldHoldPosition`; a fitted hand socket may retain the same reach residual as Stage, rather than moving bones unnaturally to force marker equality.

## Metadata and gates

The manifest separates strict `inputs` (saved sources, checked poses, recipe and capture helpers) from historical `codeProvenance` (the app/authoring context at capture). Both stay frozen during a fresh capture. Normal validation requires exact pixel-input hashes; unrelated navigation or presentation comments can change without rebaking. Hosted assembly tests independently reject semantic geometry, equipment, pose or material drift, including mutations. Historical code hashes remain context rather than comparisons with every current app file. The manifest records Blender/build/Swift versions, camera/axes/scale, world lighting/colour/alpha, page dimensions/hashes, source canvases/crops/pivots, phase/loop samples and unsupported states.

Schema 2 additionally retains all **21 named boxes** per frame: 17 mannequin proxies plus blade, crossguard, grip and shield, with position, unit-quaternion rotation, positive size and colour. Runtime uses their actual capture geometry with projected atlas UVs and standard unlit colour/alpha materials. It must not substitute one inflated plane or reuse these render boxes as gameplay collision/contact authority. Compact ground/root/foot/hand/grip/hilt/tip landmarks remain independently checked. Foot-joint markers are not silhouette corners: actual box corners supply canvas and grounding checks.

Offline mutations cover PNG signature/CRC/bounded decoding and all five row filters, page hashes/dimensions/overlap, decoded alpha borders, source crop/pivot projection, missing directions, both cycle/action metadata, source drift, nonfinite transforms, exact box membership/bounds/colours and grounding. Pure packing tests also check pixel preservation and pivot invariance. Run the fresh payload tests and native Stage/resource checks; implementation alone is not a passing-capture claim.

The [original P2 result](../docs/reviews/p2-sprite-presenter.md) reports failed flat-card floor/weapon depth and unaccepted colour matching. The [new source-bound evidence](../docs/reviews/sprite-depth-and-motion.md) records passing selected-pose flat-storey registration/depth with effective negatives, ordinary stair/gameplay routes and actual Release startup. This does not erase the original failure or establish terrain-aware feet, universal ramp depth, colour matching, loaded residency or phone acceptance. Preserve the Debug 3D control and report moving Guard/other unsupported states and phone limitations explicitly. No shader system, large depth offset or new artwork is assigned.
