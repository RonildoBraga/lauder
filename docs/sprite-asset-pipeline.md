# Sprite assets and production pipeline

**Status: organisation proposal, not an implemented sprite pipeline.** The current preview still renders 3D geometry. [ADR 0025](decisions/0025-hybrid-sprite-experiment.md) owns the experiment's scope and gates; this document proposes where its future tools and outputs would belong. P1/P2 remain paused while the simpler pose-only result is evaluated. No new exporter, atlas, renderer or asset conversion is assigned by this layout.

## What the game renders today

| Element | Current rendering | Evidence |
| --- | --- | --- |
| Hero and sentries | Real 3D rigid limb boxes on a 17-joint hierarchy, driven by Blender-exported poses | [Mannequin](../apple/sources/world/Mannequin.swift), [pose library](../apple/sources/content/MannequinPose.swift) |
| Sword, shield, focus ring and attack warnings | Separate 3D entities and meshes; some warning materials are unlit | [DuelStage](../apple/sources/world/DuelStage.swift) |
| Outdoor ground, house walls, floors, roof, stairs and markers | Primitive 3D geometry with floor/camera-aware visibility | [EnvironmentPresentation](../apple/sources/world/EnvironmentPresentation.swift) |
| HUD, touch controls, Pause and outcome panels | SwiftUI/UIKit interface over the RealityKit view; these are not world-space sprites | [GameView](../apple/sources/interface/GameView.swift), [TouchControls](../apple/sources/interface/TouchControls.swift) |
| Animation payload | Bone/pose JSON, not images or sprite-sheet metadata | [mannequin resource](../apple/sources/content/mannequin.json), [authoring contract](../blender/animations/mannequin/README.md) |

There are **no sprite sheets, sprite cards or sprite animation player in the active game**. The current [held style](../apple/sources/world/MannequinStyle.swift) refreshes idle/travel base poses at 12 Hz while preserving continuous facing, live grip fitting and contact-action/reaction samples. It changes how a 3D mannequin moves, not how its pixels are produced. It is neither eight-direction sprite playback nor a lower-frequency gameplay simulation. [The comparison record](reviews/p0-continuous-facing/README.md) reports its actual results and limits.

The world retains the fixed orthographic 35° downward pitch / 45° yaw camera. Historical character/robot/bridge exports are recoverable at the [cleanup checkpoint](legacy-cleanup-review.md), after their approved removal from the current tree; they are not app dependencies. The app's current external content payloads are the mannequin JSON and three combat WAVs. App-icon images are interface packaging, not game sprite sheets.

## Proposed folder ownership

Keep editable models/Actions in `blender/`, introduce top-level `sprites/` for sprite production, and put the **single canonical set of runtime outputs** in the app's existing resource tree. The following is a future layout, not a list of directories created by this change:

```text
blender/
  animations/mannequin/       # existing saved rig, Actions and pose exporter
sprites/
  README.md                  # capture/regeneration instructions and provenance
  mannequin.json             # small capture recipe; not the runtime pose resource
  scripts/
    export.py                # headless Blender render and deterministic packing
    validate.py              # offline payload/metadata validation
apple/
  sources/
    content/
      mannequin.json         # existing 3D pose resource, retained during comparison
      sprites/
        mannequin-atlas.json # generated animation, frame and provenance manifest
        mannequin-atlas-0.png # generated bounded page; more only within budget
    world/                   # existing presentation seam; future bounded card presenter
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
3. **Pack:** produce bounded colour/alpha pages and one generated manifest in a temporary directory. Validate the complete set before replacing the committed runtime outputs together. Preserve per-clip union canvases with shared pixels-per-world-unit and ground origin; record every frame's pivot and rectangle. Keep gameplay travel outside the bake; normalise/reject horizontal root motion without erasing vertical body motion.
4. **Validate/package:** check committed pages/metadata without launching Blender, then use the existing Apple build and resource audit. Extend [preflight](../apple/scripts/preflight.py), [contracts](../apple/scripts/contracts.py) and their mutation tests for PNG payloads and manifest references when outputs are introduced; today's contract does not enumerate PNGs. Verify the built app contains exactly the intended assets and no scratch/source files.
5. **Present:** a later P2 presenter reads resolved actor displacement, facing and accepted action phase. It selects a frame/UV rectangle and shares loaded atlas pages. It does not control collision, stairs, floor membership, hit timing or damage. Avoid a second animation clock, per-frame image loading, a SpriteKit layer or a generic renderer framework.

The manifest should record schema version; relative source/recipe/tool hashes; Blender and dependency versions; asset attribution/licence references; camera/axes/unit conversion; directions and actor-forward convention; world scale; page dimensions; pixel/alpha format; filtering/mip intent; frame rectangles/pivots; loops; and action-phase samples. Validate finite values, ranges, page bounds, missing/pointer payloads and input/output hashes. Reuse the existing Python validation approach rather than introducing a schema framework. A stored Blender version is provenance; byte-identical PNG regeneration across different Blender versions is not promised.

## Rendering and acceptance limits

The [research proposal](research/hybrid-sprite-rendering-proposal.md) retains the detailed choices and budgets. For the first sprite candidate, test a yaw-facing upright card with the proposed pitch compensation and fixed matching world lights. An unlit colour/alpha card preserves a baked appearance but **does not receive dynamic character lighting or shadows**. A card also lacks real limb depth: existing 3D walls/floors and cutaway rules can be reused, but stairs, doorways, weapon contact and partial occlusion need new evidence. No normal/depth passes, shadow proxies or custom shader system are implied.

Keep runtime page resolution proportionate to measured screen footprint, rather than packaging high-resolution authoring masters. The initial fixed-footprint no-mip proposal needs filtering/edge tests; raw pixel byte counts exclude padding, decoding copies and GPU allocation. Measure actual texture residency, frame time and alpha overdraw before calling it mobile-safe.

P1 must first prove capture registration, pivots, alpha, bounded pages and provenance. P2 must compare actual sprite frames against the same 3D house/mannequin, preserve the existing routes and expose unsupported composed states rather than hiding a 3D fallback. It must pass the action/weapon-contact gate without quantising gameplay or weakening hit rules. Keep the existing 3D control until a decision is made. P3 still requires separately authorised physical-phone measurements and visual acceptance; Simulator routes or TestFlight availability do not replace those checks. Review each stage independently through the existing GitHub issues before expanding it.
