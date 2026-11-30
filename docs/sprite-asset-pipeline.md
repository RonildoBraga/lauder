# Sprite assets and production pipeline

The current hero uses the schema-2, six-state sprite payload and capture-matched depth geometry from [ADR 0026](decisions/0026-capture-matched-sprite-depth.md). The workshop preview in [PR #309](https://github.com/RonildoBraga/lauder/pull/309) adds baked colour to existing house surfaces. This document describes production and ownership; the [current plan](prototype-plan.md) owns branch, review and delivery status. The [original P1/P2 records](history/README.md#prototype-and-verification-chronology) retain earlier capture/card results without becoming current renderer requirements.

## Rendering in the house-preview source

| Element | Rendering | Owner |
| --- | --- | --- |
| Hero plus baked sword/shield | Directional colour/alpha pictures on the same capture's 21 body/equipment boxes, with ordinary depth testing | [SpriteAtlas](../apple/sources/content/SpriteAtlas.swift), [SpritePilot](../apple/sources/world/SpritePilot.swift), [SpriteDepthMesh](../apple/sources/world/SpriteDepthMesh.swift) |
| Enemies, their weapons and hidden hero reference | 3D rigid limbs on the retained 17-joint hierarchy and separate equipment | [Mannequin](../apple/sources/world/Mannequin.swift), [DuelStage](../apple/sources/world/DuelStage.swift) |
| Ground, house and stairs | Existing 3D geometry with floor/camera-aware visibility | [EnvironmentPresentation](../apple/sources/world/EnvironmentPresentation.swift) |
| Selected workshop surfaces | Shared baked colour atlas on the same 3D exterior faces; original cutaway groups retained | [HouseTexturePilot](../apple/sources/world/HouseTexturePilot.swift), [house contract](decisions/0027-workshop-texture-pilot.md) |
| Focus ring and attack warnings | Separate 3D meshes | [DuelStage](../apple/sources/world/DuelStage.swift) |
| HUD, touch controls and menus | SwiftUI/UIKit interface | [GameView](../apple/sources/interface/GameView.swift), [TouchControls](../apple/sources/interface/TouchControls.swift) |
| Runtime animation/texture payloads | Retained pose JSON, sprite metadata/three PNG pages, and house snapshot/metadata/one PNG page | [Pose resource](../apple/sources/content/mannequin.json), [sprite outputs](../sprites/atlas), [house outputs](../apple/sources/content/environment) |

The hero atlas contains **416 frames** across eight headings: idle, walk, run, slash, held Guard and Dodge, with 1, 12, 12, 13, 1 and 13 samples per heading respectively. Movement, continuous facing, accepted action timing and damage remain gameplay-owned. Frame selection consumes those resolved values. Moving Guard, backward/strafe composition, reactions, other attacks and death remain diagnostic or unsupported; the HUD identifies those cases. Successful stair routes do not establish terrain-aware feet.

On this preview source, Release verifies and loads both the hero and workshop before play. Loading or invalid assets block input/simulation with recovery guidance and require neutral input after preparation. The HUD identifies **baked workshop** only after the checked surfaces bind successfully. The [phone-preview contract](reviews/house-texture-phone-preview.md) distinguishes this Release behaviour from the original Debug-only house pilot and from main's retained comparison.

Debug retains the existing [3D held-style control](../apple/sources/world/MannequinStyle.swift), sprite calibration and paired house views. Fixture/export/fault/trace machinery stays Debug-only. The hidden hero reference still samples poses and fits grips, so its grip checks do not certify visible sprite contact or CPU savings. Page textures and frame meshes are shared/cached; picture changes do not decode or upload images each frame.

The camera stays orthographic at 35° pitch / 45° yaw. The hero's unlit baked colour does not receive dynamic character lighting/shadows. Capture-matched geometry addresses the tested flat-floor depth cases; it is not a per-pixel depth pass or general terrain solution. Colour matching, actual GPU residency, sustained phone performance and full pose composition retain independent gates. The [depth report](reviews/sprite-depth-and-motion.md) preserves actual evidence; upload availability and general phone feedback do not prove all those properties. Claude's [closed build 57 physical check](https://github.com/RonildoBraga/lauder/issues/281#issuecomment-7264847539) provides source-specific observations with thermal and per-texture-residency limits; new previews need their own evidence.

## Folder ownership

Keep editable models/Actions in `blender/` and use top-level `sprites/` for sprite production. The **single canonical set of runtime outputs** lives in `sprites/atlas/`, where a later Android or PC build can use the same files; the app target references that folder directly. P1 owns the production tools below and one generated output location; SpriteAtlas/SpritePilot own the presentation seam:

```text
blender/
  animations/mannequin/       # existing saved rig, Actions and pose exporter
  environments/house-pilot/   # one-way box snapshot capture and portable validation
sprites/
  README.md                  # capture/regeneration instructions and provenance
  mannequin.json             # small capture recipe; not the runtime pose resource
  atlas/                     # runtime outputs only: Xcode copies every file here
    mannequin-atlas.json     # generated animation, frame and provenance manifest
    mannequin-atlas-0.png    # three generated pages, within the shared budget
    mannequin-atlas-1.png
    mannequin-atlas-2.png
  scripts/
    Sample.swift             # actual pose/rule sampler and bounded proxy assembly
    bake.py                  # background-only Blender capture
    export.py                # orchestration and deterministic packing
    validate.py              # offline payload/metadata validation
    png.py                   # bounded RGBA8 PNG helper
    test-validate.py          # image and metadata mutation gates
apple/
  sources/
    content/
      mannequin.json         # existing 3D pose resource, retained during comparison
      environment/           # canonical house atlas, snapshot and PNG
    world/                   # sprite/depth presentation and retained 3D control
  tests/SpriteAssetTests.swift # built-bundle page presence, dimensions and SHA
docs/
  sprite-asset-pipeline.md
.local/
  sprites/                   # ignored scratch renders, packing intermediates, measurements
```

This gives sprites a dedicated production area without maintaining two copies of each generated sheet. The capture recipe selects an existing Blender source and Actions; it does not duplicate models, animation keys or gameplay timings. The generated manifest groups frame rectangles, pivots, animation samples and provenance instead of splitting these into independent files that can drift. Use globally unique resource basenames and verify the built bundle rather than assuming directory names survive packaging.

The [Xcode project](../apple/Lauder.xcodeproj/project.pbxproj) synchronises `apple/sources` and, for the app target, `../sprites/atlas`. Xcode copies the atlas files into the bundle root under their own names, so Swift's ordinary `Bundle` lookups are unchanged and there is no copy step or second atlas. The maintainer chose this shared folder so later platform builds can use the same sprites ([#315](https://github.com/RonildoBraga/lauder/issues/315)). Keep only runtime outputs in `sprites/atlas/` and its manifest independent of Swift. Do not commit intermediate frames or another atlas copy. Create directories only when their first assigned, useful files exist.

## One-way production flow

1. **Author:** saved Blender sources own mesh, rig and Actions. Render headlessly in a scratch process; do not save or change the open artist scene. Reuse the mannequin's existing provenance/export conventions and missing-linked-resource checks.
2. **Capture:** a recipe freezes camera, lighting, scale, direction basis, clips and sampling. It consumes saved assets and the [capture contract](reviews/p0-visual-comparison/capture-contract.md); the current Blender review camera is not a sprite bake camera. Capture only assigned clips: the current six-state mannequin set, without importing historical character assets.
3. **Pack:** produce bounded colour/alpha pages and one generated manifest in a temporary directory. Validate the complete set before replacing the committed runtime outputs together. Preserve fixed pose-union canvases per clip and heading with shared pixels-per-world-unit and ground origin; record every frame's pivot and rectangle. Keep gameplay travel outside the bake; normalise/reject horizontal root motion without erasing vertical body motion.
4. **Validate/package:** check committed pages/metadata without launching Blender, then use the existing Apple build and resource audit. The [preflight](../apple/scripts/preflight.py), [contracts](../apple/scripts/contracts.py) and mutation tests now enumerate PNG payloads, manifest references and the app's synchronised folders; the native Bundle test requires preserved encoded bytes and dimensions. Both app configurations disable PNG compression and text stripping after actual build evidence showed either default could rewrite the validated payload; the [P1 record](reviews/p1-sprite-bake.md#validation-and-packaging) preserves the failed and successful packaging gates. Verify the built app contains exactly the intended assets and no scratch/source files.
5. **Present:** SpriteAtlas/SpritePilot read resolved actor displacement, facing and accepted action phase. It selects a frame/UV rectangle and shares loaded atlas pages. It does not control collision, stairs, floor membership, hit timing or damage. Avoid a second animation clock, per-frame image loading, a SpriteKit layer or a generic renderer framework.

The manifest should record schema version; relative source/recipe/tool hashes; Blender and dependency versions; asset attribution/licence references; camera/axes/unit conversion; directions and actor-forward convention; world scale; page dimensions; pixel/alpha format; filtering/mip intent; frame rectangles/pivots; loops; and action-phase samples. Validate finite values, ranges, page bounds, missing/pointer payloads and input/output hashes. Reuse the existing Python validation approach rather than introducing a schema framework. A stored Blender version is provenance; byte-identical PNG regeneration across different Blender versions is not promised. Strict pixel-input hashes are separate from historical app-code provenance. Hosted bake-assembly tests compare every captured sample with the actual Stage, including bone/socket transforms, proxy geometry/materials and equipment. This catches semantic drift without forcing a new render for unrelated app comments; actual raster/depth/colour acceptance still requires renderer comparisons, separate from those assembly tests.

## Rendering and acceptance limits

Current hero pages retain runtime tier 128, fixed clip/heading source canvases, transparent-only packing crops, one-pixel packing borders and no mipmaps. The three pages total 33,482,368 logical RGBA bytes, leaving 72,064 bytes under the 32 MiB cap after the assigned +0.63-stop colour correction. The [colour report](reviews/sprite-colour-calibration.md) records exposure-dependent antialiased alpha/crop changes and unchanged world registration. Each frame's captured boxes provide geometry depth; sprite alpha discards the remaining transparent surface. This is not live character shading or physics geometry. The [current capture contract](../sprites/README.md) owns exact image, provenance and semantic-validation requirements.

The workshop's additional page is bounded to 8 MiB logical RGBA and uses 3,769,920 bytes. Its [baker/validator](../blender/environments/house-pilot) consumes the actual presentation snapshot; no hand-maintained second house or screen-space background is introduced. Opaque charts, edge-extruded gutters and retained 3D surface/cutaway ownership avoid inventing a separate occlusion system. Other rooms and continuous shell exteriors/caps remain live-lit.

Logical bytes exclude decoding copies and GPU allocation. Validate actual bundle bytes, pose/contact composition, visibility on floors/ramps, colour match and physical-device costs independently. A new clip or wider house bake must follow its assigned scope and review; the existing payload is not a generic rendering framework.

## Historical flat-card proposal and gates

The following preserves the original P1/P2 proposal. Its upright-card implementation and future-tense gates are historical; the current renderer above uses capture-matched depth and six captured states. Failed comparisons remain useful evidence rather than requirements to restore the old card.

The [research proposal](research/hybrid-sprite-rendering-proposal.md) retains the detailed choices and budgets. For the first sprite candidate, test a yaw-facing upright card with the proposed pitch compensation and fixed matching world lights. An unlit colour/alpha card preserves a baked appearance but **does not receive dynamic character lighting or shadows**. A card also lacks real limb depth: existing 3D walls/floors and cutaway rules can be reused, but stairs, doorways, weapon contact and partial occlusion need new evidence. No normal/depth passes, shadow proxies or custom shader system are implied.

Keep runtime page resolution proportionate to measured screen footprint, rather than packaging high-resolution authoring masters. The initial fixed-footprint no-mip proposal needs filtering/edge tests; raw pixel byte counts exclude padding, decoding copies and GPU allocation. Measure actual texture residency, frame time and alpha overdraw before calling it mobile-safe.

P1 must first prove numeric capture registration, pivots, alpha, bounded pages and provenance. Actual card-versus-mesh registration belongs to P2. P2 must compare actual sprite frames against the same 3D house/mannequin, preserve the existing routes and expose unsupported composed states rather than hiding a 3D fallback. It must pass the action/weapon-contact gate without quantising gameplay or weakening hit rules. The maintainer assigned the bounded review-branch phone preview; retain the Debug 3D control. Physical-phone measurements and visual acceptance remain unverified; Simulator routes or TestFlight availability do not replace those checks. Review each stage independently through the existing GitHub issues before expanding it.

## P1 canvas refinement

**Historical three-clip capture:** the 208 samples below describe the original P1 payload, before the current six-state, 416-frame extension.

The [documented P1 disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) replaces a single all-heading union per clip with 24 fixed clip+heading pose-union canvases. The always-drawn runtime sword made the former exceed 32 MiB at the 128 tier. The refinement preserves all 208 samples, resolution, common world scale and ground origin, without per-frame trim/zoom/recentering/rotation. Each heading records its own fixed pivot; P2 must test transitions using that metadata. The [P1 record](reviews/p1-sprite-bake.md) preserves the failed arithmetic and actual subsequent results; raw page bytes do not prove GPU residency.
