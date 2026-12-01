# Asset pipeline

This is the canonical contract for level, pose and image production. [CONTRIBUTING](../CONTRIBUTING.md#world-and-animation-authoring) owns contributor commands; the [prototype plan](prototype-plan.md) owns implementation/review/delivery status. The filename is retained for stable links. [ADR 0031](decisions/0031-blender-level-authoring.md) defines the implemented Blender level migration. Historical captures and release reports remain in [history](history/README.md).

## Sources and generated outputs

| Content | Editable authority | Generated runtime output | Consumer |
| --- | --- | --- | --- |
| House layout, render hierarchy and section metadata | Saved `blender/levels/house/house.blend` and its exporter | `apple/sources/content/house-level.json` | Typed level loader, gameplay layout and scene construction |
| World lighting | Saved SUN objects in the house **Lighting** Collection and scene exposure | Lighting profile in schema-2 `house-level.json` | Actor/house/workshop captures and native directional lights |
| Body rig and Actions | [Saved mannequin source](../blender/animations/mannequin/README.md) | `apple/sources/content/mannequin.json` | Mannequin reference and offline actor sampler |
| Hero/sentry images | Saved rig/poses plus [hero](../sprites/mannequin.json) / [sentry](../sprites/sentry.json) recipes | `sprites/atlas/mannequin-atlas.*`, `sprites/atlas/enemies/sentry/sentry-atlas.*` | Shared SpriteAtlas/SpritePilot resources |
| Modular house images | Checked level visual geometry plus [house capture recipe](../sprites/environment/house.json) | `sprites/atlas/environment/house/house-sprites.*` | EnvironmentSprites beneath existing visual owners |
| Old workshop comparison | Derived runtime-box snapshot and retained [pilot tools](../blender/environments/house-pilot) | `apple/sources/content/environment/` | Separate Debug control only |

Generated JSON/PNG files are delivery artifacts, not another editable model. Authoring files, scripts, notes, intermediate frames and measurements stay outside packaged directories. Scratch work uses fresh directories under `.local/`; preserve failed captures rather than relabelling or overwriting them.

## Level authoring

The #329 direction is saved Blender source → exporter → validated level JSON → Swift gameplay/presentation. One export carries layout and visual/section data so moving a wall does not require an independently edited Swift literal or another manually maintained Blender copy. The migration preserves existing structure/IDs/order/labels; the [5b97800 report](reviews/blender-world-authoring.md) records the initial export/capture parity, native checks, rendered routes, static inspection and actual Release startup. The [plan](prototype-plan.md#verification-status) distinguishes that baseline from the saved floor-Collections follow-up and its current verification/review gates.

The [house authoring guide](../blender/levels/house/README.md#inspect-by-floor) owns Collections and floor-isolation instructions. Those editor-only presets must not alter object parents, stable IDs, transforms, render flags or exported runtime data. Headless export temporarily evaluates every hidden/excluded Collection and object, then restores editor flags; it consumes the complete scene rather than just the active floor view. Render flags remain intact and runtime visibility continues through the existing room/section policy. All four saved presets export identical runtime JSON after independent reloads. Current capture/native/rendered verification remains separate in the plan; earlier results retain their recorded source hashes.

The source supplies actual editable visual meshes, semantic marker geometry, transforms, floors, stairs/connections, named markers and visibility grouping; unchanged bootstrap JSON embedded in a scene is not a geometry export. Swift retains movement/collision/navigation algorithms, room/door membership, combat/action timing, input and progression. Runtime does not execute Blender or authoring scripts. Content validation must reject missing/duplicate IDs, broken references, invalid numeric/transform data and incomplete ownership before play. Do not fall back to a stale built-in layout after a load failure.

Export from the saved source in a separate process. Never silently save or modify the open artist scene. The current world export maps Blender `(x,y,z)` to runtime `(-x,z,y)` in metres. Preserve that explicit basis independently of the actor recipe. Spatial values export on a six-decimal metre grid; quaternion/material channels retain nine significant digits. Only exact box meshes, supported primitive materials and applied positive unit scale are supported: no shear, arbitrary topology or mesh-derived physics. Collision/volume boxes remain axis-aligned and stairs Z-aligned; the current schema supports the existing −1/0/1 levels. Validate the generated resource and source provenance without requiring Blender for an ordinary app check. Editing spatial/visual content requires an intentional export; changing Swift behaviour alone does not.

The level's visual definition feeds runtime construction and house-image production through one narrow bridge: saved `.blend` → checked level JSON → actual Swift-resolved geometry snapshot → Blender part capture. `house-pilot --export-sprites` needs Simulator to record the same Float32 transforms, depth geometry and generated cap used at runtime; it does not restore Swift placement authority. Avoid duplicating that resolver's matrix/cap arithmetic in Python. Saved-level export itself is headless. The derived snapshot is a capture/parity artifact, not a second authoring surface. The [level decision](decisions/0031-blender-level-authoring.md) and exporter instructions define the bounded supported schema; arbitrary mesh physics, navigation baking, streaming and a generic world framework are outside this migration.

## Shared lighting

[ADR 0032](decisions/0032-shared-sunset-lighting.md) defines this contract in [#333](https://github.com/RonildoBraga/lauder/issues/333). Saved-light/preset/preview checks and genuine captures pass; the plan owns remaining full-app/rendered gates. World schema 2 adds one version-1 lighting profile with ID `sunset`, `exposure`, and `key`/`fill` entries containing `direction`, `colour` and `energy`. Directions are SUN emission/ray directions in runtime XYZ; colours are sRGB triples and energy is the authored Blender SUN value. Scene metadata references actual saved light IDs; it is not a second editable copy of their numeric values.

Use a low warm key and a cool fill that preserves readable faces. Hero, sentry, modular house and retained workshop capture tools resolve this generated profile, including exposure, rather than independent recipe light settings. Native directional strength uses the empirically calibrated `energy × 1000` mapping. It is not a universal lux conversion or proof of matching renderer output; assess native terrain and baked objects together. Supported primitive materials and image scale remain unchanged.

Sprite materials are Unlit: native light changes cannot relight their pixels. Edit saved SUNs/exposure, export deliberately and make fresh affected captures with source/producer receipts. Cross-part baked shadows/AO stay disabled so a removed roof leaves no painted shadow. The fixed orthographic capture camera and depth/room ownership remain unchanged. This adds no dynamic day/night system or runtime sprite-relighting pipeline.

The [house guide](../blender/levels/house/README.md#lighting-preview) owns session preview instructions. Preserving four floor presets and shared profile data does not establish visual parity, indoor readability, mobile performance or a successful capture; the plan records those separate gates.

## Actor capture

The shared offline Swift sampler compiles with each recipe's declared `runtimeSources`, loads checked poses and resolves the same action/arm-fit helpers as the app. The full standard check also compiles this executable independently; Xcode's app build cannot establish that its smaller source list is complete ([#325](https://github.com/RonildoBraga/lauder/issues/325)). Actual Stage assembly tests independently compare bones, equipment, dimensions, materials, sockets and phases, including deliberate drift mutations.

| Appearance | Clips and samples per heading | Frames | Captured geometry |
| --- | --- | ---: | --- |
| Hero | Idle 1; walk/run 12 each; slash/dodge 13 each; held Guard 1 | 416 | 17 proxies plus blade, crossguard, grip and shield |
| Sentry | Idle 1; walk/run/backward/left/right strafe 12 each; sweep/thrust 13 each; hit 5 | 736 | 17 proxies plus long blade, crossguard and grip; no shield |

Both use eight headings: −135°, −90°, −45°, 0°, 45°, 90°, 135°, 180°. Runtime forward is −Z, up is +Y and units are metres. The retained actor source conversion is Blender `(x,y,z)` → runtime `(-x,z,y)`; transforms preserve mesh-local axes. Heading retention is visual only. Continuous rule facing, movement, collision and attack direction are never snapped by picture selection.

The runtime tier remains 128: **84.464404 pixels per projected metre**, from `128 / (1.85 × cos35°)`. The offline 256 tier doubles image scale and cannot publish runtime output. Capture camera is orthographic at 35° pitch / 45° yaw. The shared-lighting path resolves key/fill directions, sRGB colours, SUN energies and exposure from the checked world profile; do not retain independent numeric copies in actor recipes. Keep Standard/sRGB, gamma 1 and declared antialias samples. The earlier 3.4/1.2 energies and 0.63 exposure belong to the dated capture reports, not the new sunset authority. Disable shadows, motion blur, depth of field, compositing and sequencer effects.

Each clip+heading uses one fixed pose-union rendering canvas with common world scale and ground origin. Normalise horizontal root travel before grounding/arm fitting, retaining vertical pose motion; rules own travel and lunge displacement. Only transparent integer margins may be cropped for packing. Store source size, crop, rectangle, pivot and projected landmarks; packed pivot/landmarks subtract the same crop origin. No rescale, recenter, per-frame pose fit or atlas rotation may hide a failed budget.

Actor action phases sample 0, .25, .5, .75 and 1. Windup 1/active 0 share sample 4; active 1/recovery 0 share sample 8, giving 13 physical poses. Source pose time and accepted phase stay distinct; thrust equipment uses the live blade-reach rule. Locomotion consumes resolved displacement. Sentry hit samples span the authored event start (0.08 s) to clip end (0.6 s); they add no reaction clock.

## House images

The [house exporter](../sprites/scripts/house-export.py) consumes the derived `geometry.json` from the Blender-authored level's runtime construction and captures each independently visible box part in isolation at the same fixed camera, at 40 pixels/metre. The current 133 instances reuse 66 captured archetypes. Identical size, rotation, colour and lighting mode may share an archetype; translation remains an instance transform. Keep stable source IDs and complete matching geometry. Capture real exported RGB/unlit intent using the bounded shader and checked shared world lighting profile. Native 3D controls receive exported roughness/metallic values; images do not reproduce arbitrary material graphs, textures or all Principled settings. Unsupported source shader settings are rejected rather than silently ignored. Exclude cross-part shadows/AO: removing a roof must not leave its shadow painted into a floor.

Apply images to matching depth surfaces beneath the existing roof, floor, wall, door, gate and cap parents. Source parents retain transforms, bounds and visibility/clipping ownership. Opaque reductions continue to conceal room content outside. Do not substitute a whole-building billboard, infer collision from images or maintain a second house layout to make a capture fit. Ordinary outdoor terrain and gameplay/UI cues retain native presentation.

The old workshop face atlas remains a separate Debug comparison with its original frozen evidence. It is not loaded alongside the replacement house family in ordinary scene-sprite play. Its editable Swift geometry is superseded for new level authoring; the new derived runtime snapshot resolves Blender-authored data rather than a second layout. Historical evidence is unchanged.

## Packing, budgets and provenance

Runtime pages are straight RGBA8 PNG, at most 2048 pixels per dimension, without mipmaps. Retain four-pixel source padding, two-pixel transparent RGB bleed and one transparent packing-border pixel per cropped frame. Decode alpha bounds independently using exclusive right/bottom limits; adjacent packed content therefore has two transparent pixels between opaque silhouettes. Every frame must contain pixels surviving the runtime alpha threshold, not merely nonzero alpha. Images use ordinary unlit colour/alpha and matching depth reads/writes; this is not dynamic relighting or a per-pixel depth atlas.

| Family | Logical RGBA ceiling | Verified sunset capture allocation |
| --- | ---: | ---: |
| Hero | 32 MiB | 33,395,968 bytes / 31.848877 MiB |
| One shared sentry family | 64 MiB | 61,442,048 bytes / 58.596 MiB |
| House | 32 MiB | 13,795,328 bytes / 13.15625 MiB |
| Combined loaded candidate | 112 MiB | 108,633,344 bytes / 103.600830 MiB |

All four sunset image families were genuinely captured from the shared profile and pass portable validation. The scene set has three hero pages (416 frames), four shared sentry pages (736 frames) and one house page (66 archetypes / 133 instances). Hero packing changed; prior PNG sizes/results remain attributed to the [floor-Collections report](reviews/blender-floor-collections.md) and [earlier scene-sprite report](reviews/scene-sprites.md). Both guards share images/cached meshes; do not multiply the family allocation per instance.

The separately retained workshop control has 26 boxes / 156 faces on one 1,020 × 924 page, **3,769,920 logical RGBA bytes**. It never loads alongside the replacement house family and is excluded from that combined scene allocation. [ADR 0030](decisions/0030-scene-sprite-presentation.md) preserves the original provisional-budget misses: the sunset house still exceeds the aspirational 8 MiB target while remaining below its unchanged 32 MiB ceiling. Preserve failed output and obtain an explicit reviewed budget change rather than silently dropping states, lowering scale or loosening a gate. Logical bytes exclude mesh buffers, CPU decode copies and engine/GPU residency; they do not establish phone memory or frame pacing.

Manifests separate strict pixel `inputs` from historical `codeProvenance`. Both are frozen during a capture; normal validation compares exact producer/input hashes and semantic assembly/layout, rather than forcing a new bake for unrelated application comments. A changed producer needs a genuine fresh capture, never edited fingerprints pretending old images used new code. Record saved/linked source hashes, tool versions, exact settings, page hashes/dimensions and capture geometry. House captures additionally bind the saved Blender level, world manifest, checked level JSON and producer hashes; native checks compare fresh runtime construction with captured geometry. Verify actual alpha/crops/pivots, phase/loop metadata, finite transforms, ownership and bounds. A recorded Blender version does not promise byte-identical output across versions.

## Packaging and validation

Xcode synchronises `apple/sources/` and `sprites/atlas/`, copying runtime resources into the app under their basenames. Keep those basenames globally unique. Preflight and source contracts enumerate all manifests/pages, reject missing or pointer payloads, orphan outputs, stale copies and basename collisions, and verify target membership. Native Bundle tests check encoded PNG hashes/dimensions and aggregate budgets. Both app configurations disable PNG compression and text stripping so the build preserves validated bytes. No authoring source or scratch capture belongs in the bundle.

Use portable level/pose/image validators and mutations, the recipe-specific sampler compile, the full standard check and actual Stage/binding tests. Keep actual raster/depth/contact comparisons separate from metadata or hidden-reference grip measurements. Ordinary routes verify input-driven stairs, pursuit, two-enemy pressure, cutaways and reset; static fixtures freeze the rule clock and cannot replace them. Normal Release startup must be checked separately from Debug fixtures. Commands are in [CONTRIBUTING](../CONTRIBUTING.md#world-and-animation-authoring) and the short [sprite tools guide](../sprites/README.md).

The original [P1 capture record](reviews/p1-sprite-bake.md), [flat-card failure](reviews/p2-sprite-presenter.md), [depth/motion report](reviews/sprite-depth-and-motion.md), [colour calibration](reviews/sprite-colour-calibration.md) and [scene-sprite report](reviews/scene-sprites.md) retain their exact-source results. The current pipeline does not establish arbitrary slope/terrain-aware feet, every hero pose composition, layered recoil, dynamic image shadows, artistic acceptance or sustained phone performance. Review, merge, TestFlight availability and physical acceptance retain separate evidence.
