# Asset pipeline

This is the production contract for the sprite-only renderer in [ADR 0038](decisions/0038-sprite-only-presentation.md). [CONTRIBUTING](../CONTRIBUTING.md) owns commands, [architecture](architecture.md) owns runtime boundaries, and the [prototype plan](prototype-plan.md) records actual verification and delivery. Historical reports describe their frozen sources, not another active renderer.

## Sources and generated outputs

| Editable authority | Generated output | Runtime consumer |
| --- | --- | --- |
| `blender/levels/house/house.blend` and its exporter | `apple/sources/content/house-level.json` | Typed layout, geometry, stairs, collision and section ownership |
| Saved mannequin rig/Actions and actor recipes | `mannequin.json`, hero/sentry atlas images and manifests | Shared pose data and sprite presentation |
| Linked `blender/lighting/house/house-lighting.blend`, saved house and production capture recipe | Placed house images and `sprite-lighting.json` | Environment sprites and approximate actor colour |

Keep the existing top-level responsibilities: `blender/` holds editable sources/exporters, `sprites/` holds capture/packing tools, recipes and canonical atlases, and `apple/` holds runtime rules/presentation. Authoring sources, scripts, receipts, intermediate frames and scratch measurements never join the app bundle. Generated data is not a second editable level.

## Level authoring

Edit the saved house through its [authoring guide](../blender/levels/house/README.md). The exterior walls are one connected hollow mesh with actual door and window apertures. Keep the roof, floor and internal partitions separately controllable. An explicit shell update derives the hidden, selection-locked delivery pieces from that evaluated mesh; export rejects stale geometry or material ownership. Do not assemble or edit those generated pieces manually. Additional floors and stairs are absent from the current saved world. Floor-isolation presets affect inspection only; export must evaluate the complete source and restore editor flags. Use a separate headless process or scratch copy; do not save the open artist document as an export side effect.

The world basis is Blender `(x,y,z)` to runtime `(-x,z,y)` in metres. Spatial exports use the existing six-decimal metre grid and checked transforms. The connected source is restricted to manifold orthogonal walls. Its occupied volume is decomposed into exact boxes for the existing runtime schema, collision projection and sprite capture, rather than adding arbitrary mesh collision or a second spatial framework. Window sills remain movement-blocking. Camera-only seals conceal interiors outside without filling the physical apertures used by the bake; windows do not become navigation doorways.

The production bridge is saved Blender source → checked level JSON → actual Swift-resolved geometry snapshot → Blender part capture. `house-pilot --export-sprites` builds the current sources and records the runtime Float32 transforms, cap geometry and stable identities before atlas loading. It rejects `--app` reuse for this producer. Keep its `input-binding.json` beside the geometry: capture checks frozen build sources, executable/resource binding and geometry hash, then consumes that capture-time provenance instead of stamping current code onto an old export. The snapshot is a derived capture artifact, not an editable map.

## Actor images and depth

Use the existing body rig/Actions, shared sampler, neutral/soft-shaded capture recipe and fixed orthographic camera: 35° pitch, 45° yaw, with the established world scale. Retain every production clip, heading, sample and action phase. Continuous movement/facing remains independent of sampled eight-direction images. Neither animation pixels nor playback determine combat timing.

Keep per-frame capture boxes, pivots, crop, landmarks and phase metadata. Images project onto the capture's actual surfaces with depth reads/writes and the checked alpha cutoff. A flat card or whole-building billboard cannot replace this geometry without proving equivalent contact/occlusion. Sprite depth never becomes collision authority.

Both sentries share one appearance resource. Image deduplication may share identical RGBA payloads/rectangles, but each frame retains its own pose, phase, pivot, geometry and instance state. Validate shared pixels explicitly and reject partial overlaps or tampering. Do not infer equal images from matching shape alone.

## Shared lighting

Preserve sunset outside and candlelit interiors using the saved lighting source. Static colour, shading and physical-light occlusion are baked into environment images. Camera-hidden roofs/walls still block light in the bake. Actors, moving doors/gates and authoring helpers must not contribute stale shadows or bounced colour to other images. Record the production bake’s physical-shadow policy explicitly: the saved shadowless SUN preview settings and scratch bake settings are different, deliberate controls; do not claim they are identical.

Actors use a neutral/softly shaded family and a small baked per-floor RGB field for approximate colour modulation. The field uses the same checked lighting source. Its current white-probe samples are AgX display-RGB tint multipliers, not physical irradiance or a linear-light relighting solution. Validate bounds, sampling units, finite colours and valid cells; respect current room/exterior membership, wall boundaries and stair transitions. Clamp to a readable minimum and prevent interpolation from leaking candle warmth through a wall or into the street. This is not physical relighting, dynamic GI or duplicated per-room actor atlases.

Field rows increase in runtime Z and columns in X, starting at the first cell centre. Convert PNG's top/high-V row order to that logical order by reversing its rows; the probe UV and world coordinates remain unchanged. Verify orientation with asymmetric data and actual corner-light probe controls.

Portable field bounds match the runtime: 2–128 samples per axis, at most 10,000 cells and finite origin coordinates within ±100 metres. The receipt records actual exposure, view transform, look, display and gamma after applying the resolved recipe; validation checks those settings and the recipe fingerprint.

Ordinary terrain/cues may retain simple 3D materials and shadowless outdoor lights. Production sprites use unlit materials. Runtime light changes cannot update their baked appearance; a lighting edit requires the affected source export and genuine captures.

## House images

Capture each visual owner at its actual world placement in the full physical house. Identical geometry near different candles can require different pixels. Other static geometry remains an occluder while invisible to the camera; this is separate from the runtime cutaway policy. Preserve the owner's local capture basis, geometry, bounds and section parent.

Share house pixels only after proving equality. Keep every instance's transform, depth and visibility metadata independent. Do not bake a particular camera-cut state or movable door into the floor. Verify the outside/inside doorway boundary, the ground rooms, objective/recovery props and restored cutaways with actual rendered controls. An outside cutaway must not reveal interior props or actors.

Capture unlit caps, context strips and cues with pure Emission, Standard view transform, no exposure offset and no denoising. This retains declared sRGB colours; a denoiser can corrupt tiny constant-colour cues. Verify lights-on/off pixel equality so a sealing image cannot reflect interior candle patterns. Lit surfaces retain AgX, the resolved exposure and denoising; record both actual pipelines.

Cutaway wall-base tops and doorway jambs use authored architectural colour through the lit transform for camera rays, keeping their original physical surface for other rays. Their output is not the literal declared sRGB colour. Derive those owners from the exported wall/doorway relationships; do not maintain building-specific ID exceptions. Physical neighbours continue to block light. This deliberate section treatment makes exposed cut faces readable without baking a particular runtime cut state or revealing an interior.

## Packing budgets and provenance

Pages remain straight RGBA8 PNG with no mipmaps and maximum dimension 2048. Preserve fixed capture scale, padding, transparent RGB bleed, packing borders and runtime-surviving alpha bounds. Deterministic packing/exact deduplication may reduce allocation; it must not rescale or drop animation states.

Production packing keeps its eight-page limit per family. The existing offline 256-tier quality export can use additional bounded-size pages; it cannot publish or become a runtime payload. Keep its comparison allocation separate from the shipped budgets below.

| Family | Logical RGBA ceiling |
| --- | ---: |
| Hero | 32 MiB |
| Shared sentry | 64 MiB |
| House | 32 MiB |
| Combined loaded production families | 112 MiB |

Count allocated page dimensions, not compressed PNG sizes. A failed budget needs an actual packing/bake result and an explicit reviewed decision, not edited totals or omitted frames. Runtime compression does not change this source accounting. Mesh buffers, decoded copies and process/GPU residency are separate costs. The proposed RealityKit runtime ASTC encoding method is unavailable on iOS; do not assume it solves either budget.

Freeze pixel-producing inputs before capture. Receipts bind actual sources, producer code, geometry, settings and output hashes; historical code provenance is distinct from strict pixel inputs. A changed producer requires a genuine affected capture, never fingerprints edited to pretend old pixels were newly generated. Prepare validation/source-graph changes before final production capture to avoid repeated full bakes.

## Packaging and validation

Xcode packages canonical hero, shared sentry and house pages/manifests from `sprites/atlas/`, plus required level/pose/light-field JSON and current sounds. Basenames must be globally unique. Retired native surface/indirect uploads and room/candle/workshop diagnostic payloads are not production resources. Keep PNG compression/text stripping disabled so validated bytes survive copying.

Preflight, source contracts and native Bundle tests reject missing/LFS-pointer/stale/orphan resources, conflicting names and mismatched hashes/dimensions. The offline sampler must compile from its recipe's source list separately from the app. Validate actual loaded textures, depth buffers, independent instances and clipping in addition to metadata. Missing production assets block play rather than falling back to a native renderer.

Run `./scripts/check`, including actual optimized Release startup/asset tests, and ordinary rendered routes. That portable/Xcode check does not launch Blender: the saved-owner, duplicate-shadow, light-isolation, probe-axis and section/Emission pixel regressions are separate manual headless checks in the [lighting guide](../blender/lighting/house/README.md). Static captures do not establish traversal, lifecycle, physical controls or sustained efficiency. Phone acceptance and frame/GPU/memory/thermal measurements retain their actual workload and device conditions; selecting sprites alone establishes no shadow method or battery saving.
