# Hybrid sprites in the existing 3D game — research and proposal

**Date:** 29 November 2026. **Status:** P0 assigned after review; sprite production remains proposed.
**Tracking:** [review #277](https://github.com/RonildoBraga/lauder/issues/277), [proposed ADR 0025](../decisions/0025-hybrid-sprite-experiment.md).

The maintainer requested research, an architecture/pipeline audit, incremental tasks and Claude's independent review before significant changes. That research assignment did not approve implementation. The maintainer subsequently assigned P0 with “Go ahead with your recommendation, starting with P0. Check Claude’s feedback on PR #282 and address any findings before implementing the comparison using the existing house and mannequin.” P0 may implement the bounded Debug comparison; it does not assign the sprite exporter/runtime, new characters, merge or release. TestFlight 0.1.0 (52), source `06bf5d7`, remains the playable control; the inspected documentation checkpoint is `e218c48`.

## Recommendation

Keep RealityKit and all current game rules. Start with **P0: the current 3D mannequin versus eight drawn headings and a 12 Hz held base pose**, keeping continuous props/live arm fitting and the existing camera/materials/lights. A later, separately assigned sprite presenter can use that comparison as its control. Use the current Blender mannequin and house so new artwork does not disguise rendering differences. Decide from matched images, combat readability and a single later phone checkpoint before expanding the pipeline.

The box mannequin is a technical control, not a fair verdict on the final illustrated art's charm. If the technical pilot succeeds, separately agree on one representative appearance sample and use that same sample in both renderers before aesthetic adoption. This does not authorise new character production or restoring a historical asset now.

For the later sprite pilot, start with fixed-camera colour/alpha sprites. P0 preserves the current no-authored-shadow control in both arms; it adds no blob/shadow feature. If a contact shadow is later chosen, apply the same explicitly approximate policy to both comparison arms. Do not promise full dynamic character lighting or physically accurate shadows from a flat image. If those are essential to the intended look, stylised 3D is the simpler starting choice. Preserve dynamic world rendering in either option.

Use antialiased source renders and evaluate linear filtering; nostalgia does not require pixel art, nearest-neighbour filtering, a low-resolution framebuffer or snapping movement to a pixel grid. High-resolution authoring masters can produce appropriately sized device assets rather than forcing large textures into the app.

## What established projects demonstrate

Dead Cells' artist describes a rigged 3D production workflow that exports animation frames and normals, making pose/timing changes economical. That supports keeping editable Blender sources; it does not establish our renderer's depth or lighting correctness. [First-person production account](https://www.gamedeveloper.com/production/art-design-deep-dive-using-a-3d-pipeline-for-2d-animation-in-i-dead-cells-i-).

Acquire's Octopath Traveler II interview describes combining 2D characters with mostly 3D backgrounds and the work needed to make the result look natural. The useful lesson is coordinated camera, lighting and art direction rather than a particular pixel treatment or engine. [Official developer interview](https://www.unrealengine.com/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style?lang=en-US).

Actual 3D is another route to a deliberately illustrated appearance. Arc System Works' original presentation explains controlled shading and deliberately limited animation in Guilty Gear Xrd. A modest flat-shading/stepped-pose comparison could test that principle here without its large production system. [Original developer presentation](https://www.ggxrd.com/Motomura_Junya_GuiltyGearXrd.pdf).

These are precedents for techniques, not assets to copy or evidence that their implementations transfer directly to RealityKit or iPhone.

## Current architecture: what can stay

| Existing owner | Verified current behaviour | Proposed treatment |
| --- | --- | --- |
| [WorldCamera](../../apple/sources/world/WorldCamera.swift), [CameraRig](../../apple/sources/world/CameraRig.swift), [CameraProjection](../../apple/sources/world/CameraProjection.swift) | Orthographic 35° pitch / 45° yaw; translated follow/focus and elevation; matching screen/ray queries | Reuse the selected 35° camera unchanged; record its calibration. |
| [DungeonRun](../../apple/sources/gameplay/DungeonRun.swift), [DungeonLayout](../../apple/sources/gameplay/DungeonLayout.swift) | Authoritative floor/stair identity, swept collision, triggers, package/medical/door state | Unchanged. A sprite has no gameplay collider or floor authority. |
| [DuelSimulation](../../apple/sources/gameplay/DuelSimulation.swift), input/session rules | Continuous movement/facing, committed action direction, stamina, contact, interruption | Unchanged. Never quantise damage or movement to make sprite art fit. |
| [GameWorld](../../apple/sources/world/GameWorld.swift), [DuelStage](../../apple/sources/world/DuelStage.swift) | Rules advance first; camera and presentation consume resolved state | Use the existing Figure/pose seam for one bounded comparison presenter. |
| [Mannequin](../../apple/sources/world/Mannequin.swift), [MannequinPose](../../apple/sources/content/MannequinPose.swift) | Distance-driven gait, phase-driven actions, moving Guard, reactions, weapon fitting | Reuse selection semantics; extract a small value-only selector only if both presentations need it. No second animation clock. |
| [EnvironmentPresentation](../../apple/sources/world/EnvironmentPresentation.swift), [EnvironmentVisibility](../../apple/sources/world/EnvironmentVisibility.swift) | Floor/roof cutaways, obstruction protection and visual-only fades | Reuse; verify protection against sprite visual bounds, not just current mannequin samples. |
| [Mannequin authoring/export](../../blender/animations/mannequin/README.md) | Saved `.blend` source, headless sampling, checked JSON, provenance hashes | Extend the same approach with a separate sprite capture recipe and validator. |
| Check, recordings, CI, release tooling | Source-bound tests, seven real-input routes, archive/resource audits | Retain; extend image payload/metadata validation when assets are introduced. |

The inspected mannequin contains 17 bones, 13 clips and 351 sampled poses. Runtime composition matters: thirteen raw Actions are not every combination of locomotion, Guard, reactions and weapon grips.

Two assumptions need correcting. We currently have authored stairs and local enemy approach/leash, **not a navmesh or arbitrary multi-floor enemy navigation**. The scene has two directional lights and ordinary materials, but no explicitly authored sprite shadow/receiver/proxy system. Reusing the engine does not mean those missing systems already exist. Default engine shadow behaviour is distinct from a validated character-shadow solution.

The current house layout is authoritative Swift data. Keep Blender authoritative for model/animation assets; do not create a competing Blender copy of the house's gameplay layout or restore the historical bridge's save/export policy.

## Camera and projection contract

Claude’s review recommends keeping the already selected 35° pitch / 45° yaw and dropping a redundant three-pitch study. P0 adopts that narrower scope. The following are historical geometric alternatives, not P0 camera changes:

| Candidate | Downward pitch | Purpose |
| --- | --- | --- |
| Current control | 35° | Preserve the accepted gameplay framing. |
| Mathematical isometric | `atan(1 / sqrt(2))`, about 35.264° | Equal projected lengths of the three world axes. |
| Optional classic 2:1 dimetric | 30° | A 2:1 ground diamond; not mathematically equal-axis isometric. |

The angles above follow orthographic projection geometry: for 45° yaw, ground-axis screen slope is `sin(pitch)`. A 2:1 diamond therefore uses `sin(pitch) = 1/2`. These are proposed constructions, not measurements of Eitr or another game's camera.

The 35° control is already close to mathematical isometric. Do not expect a 0.264° adjustment to produce an entirely different aesthetic. Hold actor screen size and viewport aspect constant in any comparison. Current `offset(forPitch:)` is hardcoded for three presets; an unrecognised number falls back to 35°. A candidate must update its actual offset, allowed options and shared projection tests together.

Record one bake/runtime contract: world axes and units, camera pitch/yaw, orthographic vertical span, render size/pixel aspect, ground origin, image pivot and pixel-to-world scale. The existing Blender **review** camera has different framing and lighting; it is not a valid sprite bake recipe. [Apple orthographic camera reference](https://developer.apple.com/documentation/realitykit/orthographiccameracomponent).

For the later first card, prefer an upright plane through the fighter’s vertical axis, facing the fixed camera yaw. An elevated-camera bake needs vertical compensation of `1 / cos(35°)`, about 1.221, to preserve projected pixels. This is a proposed P2 choice, not an implemented card. Do not rotate each card toward the camera's position: orthographic view rays are parallel. Camera translation and focus must not rotate a sprite's basis or change its direction row.

A camera-aligned card avoids applying camera foreshortening twice, but flattens all sprite pixels to that card's depth. Claude’s numerical review identifies wall/head clipping when anchored at the feet, or incorrect feet/stair depth if slid towards mid-body; it is no longer the preferred first card. An upright, yaw-facing card can approximate world height differently, but an already elevated-camera image needs explicit projection/scale compensation. Choose and calibrate one approach before generalising; do not fix a mismatch with arbitrary per-frame scale or offsets.

## Rendering, lighting and shadow trade-offs

| Technique | Benefit | Limitation / decision |
| --- | --- | --- |
| Standard unlit colour/alpha card | Small initial surface; preserves the bake's style | Does not respond to dynamic light or receive lighting/shadow effects. Use a matching fixed world look. |
| Alpha cutout with depth reads/writes | Visible silhouette pixels can participate in ordinary 3D depth testing | All pixels still have plane depth; threshold edges may shimmer. Profile rather than assuming faster. |
| Alpha blending | Smoother partially transparent edges/effects | Sorting, overdraw and depth-write behaviour need tests, especially with wall fades and overlapping actors. |
| Neutral colour plus normal atlas | Possible relighting experiment | More residency and coordinate conventions; cannot restore missing depth, self-occlusion or a 3D silhouette. |
| Per-pixel depth impostor | Better apparent volume/intersections | Extra assets/shaders and API feasibility; deferred, not an assumed RealityKit capability. |
| Stylised 3D | Retains real depth, equipment attachment and normal lighting integration | Needs deliberate shading/pose choices to achieve the desired charm. |

RealityKit exposes `UnlitMaterial` UV transforms, opacity masking, blending and depth controls. Masking discards pixels below its threshold; it is not ordinary partial transparency. These APIs were also checked read-only in the installed iOS SDK. That establishes available API surface, **not** a working or fast sprite renderer. A standard material should be tried before introducing Metal code. [Unlit material](https://developer.apple.com/documentation/realitykit/unlitmaterial), [opacity masking](https://developer.apple.com/documentation/realitykit/unlitmaterial/opacitythreshold), [UV transform](https://developer.apple.com/documentation/realitykit/unlitmaterial/texturecoordinatetransform-swift.property).

Depth buffers do not give a picture its original body geometry. Test an actor crossing a doorframe, another actor and a wall corner, and ascending through a floor opening. Do not globally force sprites on top or use a screen-Y painter sort for stacked floors. `ModelSortGroup` can override draw order, but cannot reconstruct limb depth; reserve it for a demonstrated local layering need. [Apple sorting reference](https://developer.apple.com/documentation/realitykit/modelsortgroupcomponent).

For baked lighting, hold the world light fixed while rendering the actor's eight world headings. Avoid strong baked shading plus runtime relighting that shades the character twice. The 3D environment may retain dynamic lights; that does not make an unlit character react to them. Normal/depth/proxy branches are outside the bounded pilot. Record a single colour/exposure match; the later unlit sprite candidate should test `applyPostProcessToneMap: false` to avoid a second tone curve, without changing the P0 mesh control. Any future relighting proposal would need its own coordinate/colour and shadow-reception proof. [Apple custom material model](https://developer.apple.com/documentation/realitykit/modifying-realitykit-rendering-using-custom-materials), [Blender render passes](https://docs.blender.org/manual/en/latest/render/layers/passes.html).

A card's real shadow is a plane's shadow, not the original character's volume. Begin with an explicitly approximate contact-shadow test on the correct floor; validate stair/receiver alignment and clipping at holes. Disable inappropriate card casting per model. An invisible 3D shadow caster is a **separate feasibility test**, not a promise: hiding a mesh or making it transparent does not establish shadow-only rendering in this non-AR path. Apple documents per-model casting controls, but they do not by themselves supply a hidden proxy or physically correct sprite receiver. [Dynamic shadow control](https://developer.apple.com/documentation/realitykit/dynamiclightshadowcomponent).

Normal/depth maps, hidden caster tricks and elaborate layer sorting should not become requirements just to rescue an unsuccessful simple pilot. If convincing dynamic character lighting/shadows and exact wall intersections are essential, prefer the stylised-3D option.

## Direction, animation and combat correctness

Keep authoritative yaw continuous. Choose a visual direction from resolved facing relative to the fixed camera, independently from travel direction. Focused strafe/backpedal must continue looking at the enemy. Retain facing when idle and add a small documented sector-boundary hysteresis. Pause must freeze selection/progress; Retry and Restart use existing reset owners.

Use resolved distance for locomotion cycle progress and accepted action phase/progress for attacks and Dodge. Reactions consume the existing normalised rule-owned hit-flash/stagger progress; they are not independent DuelAction phases. Never play a sheet on an independent timer or trigger hits from sprite frame events. Metadata phase markers align visuals with the existing rule clock; they do not own contact.

Eight equally spaced directions introduce up to **22.5°** nearest-sector error; hysteresis can increase that bound near a boundary. Test accepted action direction, sweep/thrust, Guard and focused travel immediately on either side of every boundary.

The sword and shield are separate 3D props today. Baking them into eight body views can misrepresent continuous contact; keeping them in 3D can produce a floating grip or wrong sprite/weapon occlusion. Body-only still/locomotion exports are a useful first test, but are not a complete combat solution. Require a recorded weapon/grip/contact comparison before replacement. If the mismatch cannot be resolved simply, keep 3D for the playable fighter rather than snapping its hit rules, increasing asset combinations indefinitely or concealing the mismatch with effects.

Moving Guard, backpedal, strafe, hit reactions during an owed action and procedural hand fitting also need explicit coverage. Do not bake every Cartesian combination. List unsupported pilot states, then decide whether the smallest required variants remain economical. Render all headings; mirroring would swap handed equipment and asymmetric details.

## Proposed Blender-to-sprite contract

```mermaid
flowchart LR
    A[Saved Blender model and Actions] --> B[Headless scratch capture recipe]
    B --> C[Bounded atlas pages and metadata]
    C --> D[Asset and provenance validation]
    D --> E[Small RealityKit sprite presenter]
    R[Existing resolved rules and animation phase] --> E
    R --> M[Existing mesh control]
    W[Shared 3D layout and camera] --> E
    W --> M
```

The exporter reads a saved authoritative `.blend` in a separate background process, evaluates frames/subframes and renders a scratch scene. It must not save the artist's open scene or mutate linked authored sources. Reuse current dependency/provenance checks. The installed Blender binary was inspected as 5.3.0; no scene was changed. [Background rendering](https://docs.blender.org/manual/en/latest/advanced/command_line/render.html), [frame evaluation](https://docs.blender.org/api/current/bpy.types.Scene.html).

Explicitly fix the renderer, seed, camera, film transparency, RGBA output, colour transform/exposure, resolution, pixel aspect, sampling, DOF and motion-blur policy. Do not inherit an artist's current preview settings. Compare colour transforms deliberately rather than assuming AgX or Standard will match RealityKit automatically. [Camera](https://docs.blender.org/api/current/bpy.types.Camera.html), [render settings](https://docs.blender.org/api/current/bpy.types.RenderSettings.html), [image output](https://docs.blender.org/api/current/bpy.types.ImageFormatSettings.html), [colour management](https://docs.blender.org/manual/en/5.3/render/color_management/displays_views.html).

Use one capture scale and a fixed projected ground pivot across the set. Prefer a stable union canvas per clip across that clip’s poses/headings, so idle does not pay for an extended attack; per-clip rectangles retain their own dimensions/pivot and never alter pixels/world unit. No per-frame auto-fit, atlas rotation or trimming initially. If trimming is later justified, retain original canvas, trim offset and pivot so the runtime does not recenter each frame. The minimal versioned metadata needs:

- Source/dependency/exporter hashes, Blender version/build and capture settings.
- Coordinate convention, camera basis/pitch/yaw/span, pixels/world unit and ground pivot.
- Page filename, dimensions, actual payload hash and colour/alpha semantics.
- Direction identifiers with world yaw and camera-relative row mapping.
- Clip/state key, loop policy, sample phase/progress or distance-cycle coordinate.
- Per-sample page and integer rectangle; declared supported composition states.

Capture poses in place: reject horizontal root travel, or deliberately normalise it in the declared coordinate basis and record that policy. Preserve intentional vertical bob/compression. The current mannequin has no horizontal root travel; world movement and lunge displacement come from rules. Baking a future Action's travel into its image as well would apply movement twice or let feet drift relative to the authoritative anchor.

These are proposed fields, not an implemented schema. Begin with a bounded fixed-grid packer and standard image I/O available in the chosen toolchain. Add no commercial packer, SpriteKit layer or new dependency without a demonstrated need. Published sprite formats illustrate rectangles, source canvas and animation tags; we need only our supported subset. [Aseprite CLI format options](https://aseprite.org/docs/cli/).

Handle straight/premultiplied alpha consistently, bleed edge colour into transparent margins and use adequate page gutters. The later fixed-footprint pilot should start without mipmaps (`MipmapsMode.none`) and test actual filtering, compression and black/white backgrounds. Measure render scale/viewport size; no-mip sampling still needs edge-bleed/gutter and minification checks, and is not a guarantee across arbitrary zoom or resolutions. A fixed two-pixel gutter or a half-texel inset is not a universal cure for mip bleed. Fix sampling/packing or bound the supported scale range before adding more pages. [Established packing/filtering guidance](https://libgdx.com/wiki/tools/texture-packer).

Preload shared pages and update UV/frame selection only when the frame changes. Do not decode PNGs, upload new textures or rebuild meshes/materials for every animation sample. Keep asset loading separate from visual state selection and both separate from gameplay.

Normal CI should validate committed payloads, metadata and hashes without launching Blender or requiring a GPU. Intentional regeneration uses a pinned capture environment plus visual review. Deterministic metadata/packing and unchanged source hashes are reasonable goals; byte-identical GPU images across arbitrary Blender/GPU versions are not assumed.

The existing resource contracts scan `.usdz`, `.wav` and content JSON; new PNG atlases would otherwise escape validation. Extend declarations/preflight, missing/LFS-payload checks, metadata validation and Release resource audits deliberately when the pilot is authorised. Source `.blend`, temporary frames and unused atlas tiers stay outside the app bundle.

## Mobile cost and proposed budgets

Sprites exchange some geometry/animation work for image memory, sampling, alpha coverage and authoring variants. Alpha cutout is not automatically cheaper than blending on mobile; profile both. [Arm/Android material guidance](https://developer.android.com/games/optimize/materials), [Apple RealityKit profiling guidance](https://developer.apple.com/documentation/realitykit/improving-the-performance-of-a-realitykit-app).

Our illustrative arithmetic is `directions × summed samples × width × height × bytes/pixel`:

| Example, RGBA8 colour only | Base level | Full mip chain, approximately |
| --- | ---: | ---: |
| 8 directions × 3 clips × 12 samples × 256² | 72 MiB | 96 MiB |
| 8 × 6 × 12 × 256² | 144 MiB | 192 MiB |
| 8 × 13 × 12 × 256² | 312 MiB | 416 MiB |
| 8 × 6 × 12 × 512² | 576 MiB | 768 MiB |

These are calculations, not measured app allocations, and omit gutters, unused page area, CPU copies and extra passes. An equally sized RGBA8 normal atlas doubles image storage. Actor instances can share one atlas; distinct appearances/equipment combinations require additional resident sets.

Page allocation matters: a full 2048² RGBA8 page is 16 MiB base/about 21.3 MiB mipped regardless of how many cells are occupied. A 4096² page is 64/about 85.3 MiB. PNG download size does not describe GPU memory. RealityKit exposes ASTC; 4×4 blocks store 128 bits, or one byte per pixel, but the actual loading path, format, residency and alpha quality still need measurement. [Apple ASTC reference](https://developer.apple.com/documentation/realitykit/textureresource/compression/astcblocksize).

Do not bake all 351 current poses in eight directions: that is already 2,808 images per appearance. First compare 128/256 device tiers at actual screen footprint; optional larger offline masters are an authoring choice. For example, at a 1280-pixel render height the current approximately 10.1% figure is about 129 pixels high. This example is not a measurement of the phone's current render scale.

Proposed initial budget, to agree with the maintainer/reviewer:

- One actor/appearance, eight still headings, then a small locomotion and phase-driven attack subset. Start with one bounded 2048² colour page where framing/sample count permits; do not assume 256² cells and every clip will fit.
- Aim for no more than 32 MiB incremental resident texture memory per pilot appearance and 64 MiB for two distinct appearances, including mips/duplicate allocations. These are experiment limits, not iOS limits or achieved results. If quality needs a larger tier, revisit compression, capture bounds and scope before building streaming machinery.
- Target 60 fps on the baseline phone; measure paired warmed CPU/GPU and p99 frame pacing, first-load stalls and several minutes of thermal behaviour. Investigate work beyond 16.7 ms/frame, p99 gaps beyond 33.3 ms or reproducible regressions against the 3D control. Establish the phone baseline first; Simulator timing is not phone proof.

Use the same camera, route, actor size and warm-up for comparisons. Match or record palette, exposure, light direction, pose cadence and shadow policy so unrelated style differences are not credited to sprites. Small Debug presentation-only clone tests may compare instance count versus unique atlas count without adding enemy-group gameplay. Inspect actual texture formats/mips, memory, draw calls and overdraw with Xcode/Instruments. No per-frame resource churn is acceptable. Only add a colour-plus-normal experiment after the simple look earns its extra cost.

## Incremental work and stop gates

Claude reviewed the proposal with no blocker in [#277](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813). The maintainer directly assigned P0 after review. Claude subsequently recorded a [relayed maintainer approval of the bounded P0–P2 pilot](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251169768), quoting “Approve it” from the separate maintainer session (no public permalink). This is distinct from reviewer advice. Current work starts with P0; later stages depend on passing its gates and each keeps a separate PR/review. A failed gate stops dependent work. New art, merge, phone and TestFlight remain outside the pilot.

| Stage | Task | Evidence needed before continuing |
| --- | --- | --- |
| P0 | [Camera/3D comparison #278](https://github.com/RonildoBraga/lauder/issues/278) | Freeze 35° / 45°; same house/mannequin/light/material control versus eight drawn headings and 12 Hz held base poses; record coordinate/footprint and continuous prop/IK exceptions. |
| P1 | [Exporter/metadata pilot #279](https://github.com/RonildoBraga/lauder/issues/279) | Small saved-source bake, consistent pivots/scale, correct alpha, bounded pages, provenance and offline validation; no full library conversion. |
| P2 | [World-space presenter #280](https://github.com/RonildoBraga/lauder/issues/280) | Real A/B images and all seven existing outcomes unchanged; actual sprite clip/direction/phase/visibility evidence; walls/floors/stairs, Guard/reactions and weapon/contact gates. |
| P3 | [Phone/decision checkpoint #281](https://github.com/RonildoBraga/lauder/issues/281) | Measured residency/timing and technical readability; separately approved representative-art comparison; independent cross-review and maintainer acceptance before production or delivery. |

Keep current code during the comparison rather than deleting working systems upfront. Use a bounded Debug-only presentation choice in the existing house, selected once at setup. Do not create another gameplay scene, permanent product flag or generic renderer framework. Remove only the rejected experiment's task-owned code after the decision, preserving build 52, authored sources and evidence.

Gameplay routes passing prove rule regression only: they can pass while a sprite is missing, stale or invisible. Add direct presenter assertions/diagnostics for the selected page/frame, clip, sector and phase, plus inspected rendered moments establishing that the intended visual actually appeared. Keep those observations distinct from damage/route outcomes.

Stop or prefer stylised 3D if plane-depth artifacts remain prominent, continuous melee cannot read honestly, required pose/equipment variants exceed the budget, lighting needs demand an extensive new shader pipeline, or the look is not clearly better. A successful idle/walk render is not full character replacement acceptance.

Future static props can use the same capture metadata with one pose. Keep walls, floors, stairs, door openings and important cover as 3D volumes. Do not convert the whole environment merely because a sprite exporter exists.

## Claude review disposition before P0 implementation

[Actual review](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813), source `ac244ae`: no blocker; code/SDK/numerical/link review only, no native or phone run claimed.

| Recommendation | Disposition |
| --- | --- |
| Cheap stylised 3D first; drop pitch study | Adopt for P0: keep 35° / 45°, existing palette/exposure/key `(3, 8, 5)` and fill `(-5, 4, -2)`, materials and no-authored-shadow policy. Snap only the mannequin visual basis, sample/hold base pose at 12 Hz, preserve continuous props and live grip fitting. |
| Upright, compensated card | Adopt as preferred later P2 proposal; verify projection within 2 px at all eight headings and all floors. It matches vertical-axis depth, not arbitrary limb depth. Begin with zero depth bias; any bias and prop ordering need explicit evidence, not a hidden fix. |
| Remove shadow/normal/proxy detours | Keep those outside the bounded pilot. P0 adds no shadow change. A later blob, if selected, must be matched in both arms and tested on the real floor/stair receiver. |
| Fixed world lights and one colour/tone-map decision | Adopt for the capture contract; later sprite candidate tests post-tone-map disabled and a measured colour match. No P0 colour/rendering change. |
| Quad/UV updates, white silhouette hit flash | P2 proposals only. Verify the white silhouette with atlas opacity; tint multiplication alone cannot whiten dark pixels. Never claim it works from API presence. |
| No mips; clip-sized canvases | Adopt as the initial fixed-footprint sprite candidate, with shared scale/pivot and actual page/CPU/GPU measurements. The reviewer’s approximately 21 MiB raw-cell example excludes padding/page occupancy/duplicates; it is not a residency result or proof that 32 MiB fits. |
| Bake weapons; optionally add attack headings | Later P1/P2 preferred test, not P0. Keep continuous 3D props/IK in P0. If eight baked views fail the sword/mark gate, a bounded 16-view attack trial may be proposed only within measured budget; do not silently raise budget or alter hit rules. |
| Unsupported sprite states use a declared nearest sample | Diagnostic-only P2 approximation; no invisible 3D fallback. Log unsupported states and stop full-replacement acceptance if they misrepresent combat. P0 retains all current 3D clip composition. |
| One bounded P0–P2 approval | Direct P0 assignment plus the separately relayed bounded P0–P2 approval are recorded above. Start with P0, stop on failed gates, and keep separate reviewed PRs. P3/phone/release remain separate. |
| Registration, occlusion, weapon and real-art gates | Retain. P0 proves its own live visual behaviour and identical rules; card registration, texture residency and sprite gates belong to P1/P2. Plain mannequin results establish technical behaviour, not the eventual art’s charm. |

## Review and evidence status

Completed for this proposal: current-source architecture/asset audit, primary-source research, read-only SDK/API and Blender-version inspection, dependent issue planning. No sprite exporter, sprite runtime, new camera preset, asset bake or phone performance experiment has been implemented or measured.

Claude’s actual proposal review is recorded above and its recommendations are addressed before P0 code begins. P0 implementation will receive a fresh review request on its prepared PR; that request will not imply completed implementation review. Following separately authorised work, each prepared PR should identify its author and request the other agent's independent code/evidence review on GitHub. Address findings with a PR or reasoned disagreement; do not equate CI success, a review request or one image with visual/phone acceptance.

P0 freezes the selected camera. Outstanding later decisions: calibrated sprite registration; whether approximate sprite lighting/shadows are acceptable; whether the hybrid wins the controlled 3D comparison; and whether a small pilot fits the agreed mobile budget. Resolve these before replacing production presentation.


## P0 measured result

The separately implemented [P0 comparison](../reviews/p0-visual-comparison/README.md), source e13a12f, passes the full standard check, Release build and all 14 rendered route assertions. Actual diagnostics and inspected captures confirm the intended presentation. Its contact gate fails: stepped body facing/held poses with continuous props add up to 0.252 m right-hand separation versus effectively zero in the control, plus larger shield residuals. The control’s own left residual is reported separately. P1/P2 are paused for review rather than implementing around the failure. This does not prove a later sprite with baked equipment fails; it does rule out adopting this snapped 3D arm unchanged. No sprite, new art or phone-performance result is claimed.


## Pose-only follow-up result

The separately assigned [pose-only follow-up](../reviews/p0-continuous-facing/README.md), source 6fa555b, holds idle/locomotion while keeping facing and contact actions continuous. Full checks/CI and all 14 rendered routes pass, with contact parity against the continuous control; the control’s shield residual remains explicit. The authorised internal TestFlight 0.1.0 (53) preview is available with actual Release-mode and Apple/tester proof. No sprite, new-art or measured-phone result follows from that delivery. Evaluate this cheaper 3D motion option before resuming the paused P1/P2 asset/rendering work.
