# Sprite assets and production pipeline

**Status: review-branch sprite phone preview assigned; delivery pending.** On 30 November 2026 the maintainer chose sprites and assigned phone/TestFlight delivery. P1's bake pipeline is merged. The preview prepares Release hero/equipment cards from the checked atlas; enemies/world remain 3D. Main and available build 54 remain 3D. The [plan](prototype-plan.md#sprite-phone-preview--preparation) tracks pending checks, review, CI, signing, Apple processing and tester access under [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281). The original [P2 result](reviews/p2-sprite-presenter.md) retains failed floor/weapon depth and unaccepted colour matching. [ADR 0025](decisions/0025-hybrid-sprite-experiment.md) records the new assignment without retroactively passing those gates.

## Rendering in the assigned phone-preview branch

| Element | Rendering | Owner |
| --- | --- | --- |
| Hero plus baked sword/shield | One directional unlit colour/alpha card | [SpriteAtlas](../apple/sources/content/SpriteAtlas.swift), [SpritePilot](../apple/sources/world/SpritePilot.swift) |
| Enemies, their weapons and hidden hero reference | Real 3D rigid limbs on the retained 17-joint hierarchy and separate equipment | [Mannequin](../apple/sources/world/Mannequin.swift), [DuelStage](../apple/sources/world/DuelStage.swift) |
| Ground, house, stairs and markers | Primitive 3D geometry with floor/camera-aware visibility | [EnvironmentPresentation](../apple/sources/world/EnvironmentPresentation.swift) |
| Focus ring and attack warnings | Separate 3D meshes | [DuelStage](../apple/sources/world/DuelStage.swift) |
| HUD, touch controls and menus | SwiftUI/UIKit interface, not world sprites | [GameView](../apple/sources/interface/GameView.swift), [TouchControls](../apple/sources/interface/TouchControls.swift) |
| Animation payloads | Retained bone/pose JSON plus hero atlas metadata and two PNGs | [Pose resource](../apple/sources/content/mannequin.json), [canonical sprite outputs](../apple/sources/content/sprites), [authoring contract](../blender/animations/mannequin/README.md) |

The review-branch Release verifies and loads the canonical pages before play. Loading or invalid assets block simulation/input with recovery guidance; there is no invisible controllable hero or silent 3D fallback. Only idle, run and slash are captured. Unbaked slow walk/backpedal/strafe use run approximations; Guard, Dodge and other unbaked states use diagnostic idle pictures. Dodge must not select slash. The HUD identifies **Sprite preview · enemies and world are 3D** and labels **Preview pose: …**. Gameplay owns continuous facing, actual displacement, contact and accepted action timing.

Debug retains the explicit candidate, existing [3D held-style control](../apple/sources/world/MannequinStyle.swift) and still-frame calibration. Fixture/fault/trace machinery is Debug-only. The hidden reference continues sampling/grip fitting, so reference grip checks neither certify visible sprite contact nor demonstrate CPU savings. Pages and render entities are shared/cached; picture changes do not decode/upload images per frame.

The camera stays orthographic at 35° pitch / 45° yaw. The upright zero-bias card lacks per-pixel volume and dynamic character lighting/shadows. This preview assignment does not establish completed delivery, physical controls, sustained performance or GPU residency. Historical exports remain at the [cleanup checkpoint](legacy-cleanup-review.md); app-icon images remain interface packaging.

## Folder ownership

Keep editable models/Actions in `blender/`, introduce top-level `sprites/` for sprite production, and put the **single canonical set of runtime outputs** in the app's existing resource tree. P1 owns the production tools below and one generated output location; SpriteAtlas/SpritePilot own the presentation seam:

```text
blender/
  animations/mannequin/       # existing saved rig, Actions and pose exporter
sprites/
  README.md                  # capture/regeneration instructions and provenance
  mannequin.json             # small capture recipe; not the runtime pose resource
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
      sprites/
        mannequin-atlas.json # generated animation, frame and provenance manifest
        mannequin-atlas-0.png # generated bounded page; more only within budget
    world/                   # SpritePilot card presentation and retained 3D control
  tests/SpriteAssetTests.swift # built-bundle page presence, dimensions and SHA
docs/
  sprite-asset-pipeline.md
.local/
  sprites/                   # ignored scratch renders, packing intermediates, measurements
```

This gives sprites a dedicated production area without maintaining two copies of each generated sheet. The capture recipe selects an existing Blender source and Actions; it does not duplicate models, animation keys or gameplay timings. The generated manifest groups frame rectangles, pivots, animation samples and provenance instead of splitting these into independent files that can drift. Use globally unique resource basenames and verify the built bundle rather than assuming directory names survive packaging.

The [Xcode project](../apple/Lauder.xcodeproj/project.pbxproj) synchronises `apple/sources`. A top-level `sprites/assets/` would need explicit Xcode resource references or another packaging step. Keeping canonical outputs there is viable for a later second platform, but adds machinery without a current consumer. Prefer the existing app resource tree now; keep its manifest independent of Swift. Do not commit intermediate frames or a second atlas copy under `sprites/`. Create directories only when their first assigned, useful files exist.

## One-way production flow

1. **Author:** saved Blender sources own mesh, rig and Actions. Render headlessly in a scratch process; do not save or change the open artist scene. Reuse the mannequin's existing provenance/export conventions and missing-linked-resource checks.
2. **Capture:** a recipe freezes camera, lighting, scale, direction basis, clips and sampling. It consumes saved assets and the [capture contract](reviews/p0-visual-comparison/capture-contract.md); the current Blender review camera is not a sprite bake camera. Start with the bounded mannequin pilot, not all thirteen clips or historical character assets.
3. **Pack:** produce bounded colour/alpha pages and one generated manifest in a temporary directory. Validate the complete set before replacing the committed runtime outputs together. Preserve fixed pose-union canvases per clip and heading with shared pixels-per-world-unit and ground origin; record every frame's pivot and rectangle. Keep gameplay travel outside the bake; normalise/reject horizontal root motion without erasing vertical body motion.
4. **Validate/package:** check committed pages/metadata without launching Blender, then use the existing Apple build and resource audit. The [preflight](../apple/scripts/preflight.py), [contracts](../apple/scripts/contracts.py) and mutation tests now enumerate PNG payloads and manifest references; the native Bundle test requires preserved encoded bytes and dimensions. Both app configurations disable PNG compression and text stripping after actual build evidence showed either default could rewrite the validated payload; the [P1 record](reviews/p1-sprite-bake.md#validation-and-packaging) preserves the failed and successful packaging gates. Verify the built app contains exactly the intended assets and no scratch/source files.
5. **Present:** SpriteAtlas/SpritePilot read resolved actor displacement, facing and accepted action phase. It selects a frame/UV rectangle and shares loaded atlas pages. It does not control collision, stairs, floor membership, hit timing or damage. Avoid a second animation clock, per-frame image loading, a SpriteKit layer or a generic renderer framework.

The manifest should record schema version; relative source/recipe/tool hashes; Blender and dependency versions; asset attribution/licence references; camera/axes/unit conversion; directions and actor-forward convention; world scale; page dimensions; pixel/alpha format; filtering/mip intent; frame rectangles/pivots; loops; and action-phase samples. Validate finite values, ranges, page bounds, missing/pointer payloads and input/output hashes. Reuse the existing Python validation approach rather than introducing a schema framework. A stored Blender version is provenance; byte-identical PNG regeneration across different Blender versions is not promised. Strict pixel-input hashes are separate from historical app-code provenance. Hosted bake-assembly tests compare every captured sample with the actual Stage, including bone/socket transforms, proxy geometry/materials and equipment. This catches semantic drift without forcing a new render for unrelated app comments; actual card raster/depth/colour acceptance remains P2.

## Rendering and acceptance limits

The [research proposal](research/hybrid-sprite-rendering-proposal.md) retains the detailed choices and budgets. For the first sprite candidate, test a yaw-facing upright card with the proposed pitch compensation and fixed matching world lights. An unlit colour/alpha card preserves a baked appearance but **does not receive dynamic character lighting or shadows**. A card also lacks real limb depth: existing 3D walls/floors and cutaway rules can be reused, but stairs, doorways, weapon contact and partial occlusion need new evidence. No normal/depth passes, shadow proxies or custom shader system are implied.

Keep runtime page resolution proportionate to measured screen footprint, rather than packaging high-resolution authoring masters. The initial fixed-footprint no-mip proposal needs filtering/edge tests; raw pixel byte counts exclude padding, decoding copies and GPU allocation. Measure actual texture residency, frame time and alpha overdraw before calling it mobile-safe.

P1 must first prove numeric capture registration, pivots, alpha, bounded pages and provenance. Actual card-versus-mesh registration belongs to P2. P2 must compare actual sprite frames against the same 3D house/mannequin, preserve the existing routes and expose unsupported composed states rather than hiding a 3D fallback. It must pass the action/weapon-contact gate without quantising gameplay or weakening hit rules. The maintainer assigned the bounded review-branch phone preview; retain the Debug 3D control. Physical-phone measurements and visual acceptance remain unverified; Simulator routes or TestFlight availability do not replace those checks. Review each stage independently through the existing GitHub issues before expanding it.

## P1 canvas refinement

The [documented P1 disposition](https://github.com/RonildoBraga/lauder/issues/279#issuecomment-7254507745) replaces a single all-heading union per clip with 24 fixed clip+heading pose-union canvases. The always-drawn runtime sword made the former exceed 32 MiB at the 128 tier. The refinement preserves all 208 samples, resolution, common world scale and ground origin, without per-frame trim/zoom/recentering/rotation. Each heading records its own fixed pivot; P2 must test transitions using that metadata. The [P1 record](reviews/p1-sprite-bake.md) preserves the failed arithmetic and actual subsequent results; raw page bytes do not prove GPU residency.
