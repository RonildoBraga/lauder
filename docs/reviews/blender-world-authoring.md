# Blender-authored world verification

Codex — implementer. Checked on 1 December 2026 with Xcode 27.2, Blender 5.3.0 and an iPhone 17 Simulator for [#329](https://github.com/RonildoBraga/lauder/issues/329) / [PR #331](https://github.com/RonildoBraga/lauder/pull/331), stacked on [#328](https://github.com/RonildoBraga/lauder/pull/328). Implementation and captured inputs are frozen at `5b9780060f886e2358206c5a18ca2359f3539e6d`; later documentation/evidence updates do not alter the captured source. This is source and Simulator evidence, not phone acceptance or a release.

## Source and ownership

The editable source is [house.blend](../../blender/levels/house/house.blend). Its [exporter](../../blender/levels/house/export.py) produces [house-level.json](../../apple/sources/content/house-level.json) and a [provenance manifest](../../blender/levels/house/manifest.json). Actual saved meshes/materials and semantic markers drive the export; structure metadata supplies roles, IDs, order and references rather than an embedded coordinate snapshot.

| Artifact | SHA-256 |
| --- | --- |
| Saved Blender source | `53c3a0a28cf1abbff36ec47627f43d294b589d68ebf7f52c8de7691c33ebb5ef` |
| Generated level JSON | `240d28e4e710fcda1bd1c1934849abf5c1edfbe41f8d5983095c525d820ce737` |

The first migration retains three levels, two stairs, all 182 visual nodes, hierarchy/list order, labels, IDs and links. The maximum pre-migration-to-export numeric difference is **1.618530273 × 10⁻⁶ metres**. Shared wall owners move collision and visible base/top pieces together. Swift retains simulation, input, collision/navigation algorithms and visibility rules; no handwritten-coordinate fallback remains.

This bounded schema supports exact box visuals, applied positive unit scale, axis-aligned semantic volumes, Z-aligned stairs and the current −1/0/1 levels. Unsupported topology, transforms and shader inputs fail explicitly. It does not implement arbitrary mesh physics, texture import, navigation baking or world streaming. The [canonical pipeline](../sprite-asset-pipeline.md) owns these limits and regeneration commands.

## Source, native and image checks

- Saved-source export and portable provenance/geometry verification: **PASS**. Seven portable level tests and fifteen independent headless scratch-Blender controls pass. A wall-owner translation updates collision plus visuals; a material change updates RGB. Invalid IDs, geometry, links, transforms, unsupported shader inputs and local/inherited clipping-owner rotations reject. The canonical source hash stays unchanged.
- Full `./scripts/check`: **PASS**. This includes source/packaging declarations, level validation, actor/house payloads, card/probe tests, the separate sampler compile, retained workshop controls, offline release/recording/privacy contracts, generated sounds/icon, Swift formatting, app build and hosted Swift Testing. The native-test interval was 160.994 seconds.
- Runtime loaders reject malformed geometry, hierarchy cycles, aliases/type mismatches, incomplete layout coverage and unsafe clip frames before scene construction. Native tests cover current candidate/legacy selection; a packed-house mutation with nonzero alpha below the runtime threshold fails validation.
- Hero and sentry images were genuinely re-rendered. Their encoded PNG pages, frames, clips and assembly metadata are **byte/semantic identical** to the previous capture. Producer receipts are refreshed from actual capture rather than relabelled hashes.
- House and legacy workshop images were genuinely re-baked from their actual Swift-resolved snapshots. House retains **133 instances**, sharing **66 archetypes** after micrometre normalisation merges equivalent primitives. The current house page uses **13,795,328 logical RGBA bytes**; all scene families total **108,719,744 bytes / 103.6832 MiB**, below the unchanged 112 MiB ceiling. The house still exceeds its aspirational 8 MiB target. Logical bytes exclude CPU copies, mesh memory and engine/GPU residency.
- Release Simulator build and independent Bundle byte audit: **PASS**. The checked level JSON, three manifests and all eight scene PNG pages are preserved exactly. No Blender source is packaged.

The production chain exercised here is saved Blender → checked level JSON → ordinary Swift scene construction → actual Float32/cap geometry snapshot → headless Blender part capture. The derived snapshot is not another authoring layout. Its Simulator requirement does not apply to saved-level export itself.

## Rendered ordinary gameplay

```sh
./apple/scripts/playtest --sprite-pilot
```

All twelve routes pass: **69 steps / 19,393 rendered frames**. Every frame passes the live scene gate: current authoritative visible guard IDs, pose inputs and actual bound frame/mesh/page/material/UV, one shared sentry family and 133 house pieces. The hero trace verifies loaded resources and current depth bindings.

| Route | Steps | Frames | Simulated seconds |
| --- | ---: | ---: | ---: |
| `outdoor-cutaway` | 6/6 | 1,760 | 29.52 |
| `outdoor-defence` | 3/3 | 625 | 10.99 |
| `outdoor-focus` | 5/5 | 1,449 | 26.14 |
| `outdoor-journey` | 8/8 | 5,230 | 89.88 |
| `outdoor-lunge` | 4/4 | 594 | 10.49 |
| `outdoor-pressure` | 4/4 | 1,408 | 24.23 |
| `outdoor-pursuit` | 4/4 | 1,288 | 21.74 |
| `outdoor-recovery` | 4/4 | 141 | 2.59 |
| `outdoor-retreat` | 4/4 | 661 | 11.30 |
| `outdoor-shortcut` | 8/8 | 4,582 | 78.77 |
| `outdoor-sprint` | 5/5 | 396 | 6.79 |
| `outdoor-wall-contact` | 14/14 | 1,259 | 21.18 |

These cover the objective journey, both stairs and directions, guard pursuit across levels, two-enemy pressure, held wall contact, exterior/doorway visibility, shortcut persistence, Retry, Focus, sprint, defence, lunge and recovery. Simulator timing does not establish sustained iPhone performance.

![The same sentry pursues the hero upstairs in the exported house](blender-world/stairs.jpg)

![Exterior reduction preserves footing while concealing the interior](blender-world/sealed-cutaway.jpg)

## Static, legacy and startup checks

Ten static scene-sprite views pass: workshop, entrance, stairs, upper floor, cellar, east/west exteriors, east/west contact and retained east doorway. Every record reports 133 house bindings, zero rule clock and no section errors. Doorway threats have enabled sentry sprites and matching requested/bound frames; exterior/contact views conceal interiors. The west exterior retains its 0.28 m opaque cap. Direct inspection of stairs, cellar, west exterior and east contact found no obvious new registration, double-render or clipping defect.

```sh
./apple/scripts/playtest outdoor-pursuit --sprite-pilot --house-textures
```

The explicit legacy control passes separately: **4 steps / 1,285 frames**. It uses hero sprites, the bounded workshop atlas and 3D sentries, with zero scene-sprite frames/house bindings. This verifies the addressing change for #328's renderer-selection finding.

The existing Release app was installed in-place and launched in Simulator without Debug arguments. After resource preparation, the world and hero appeared with “Sprite characters · sprite house · 3D terrain”, without an asset-failure banner. The loaded-world screenshot below establishes startup, not cold-start duration or controller input delivery.

![Normal Release startup with the Blender-authored world](blender-world/release-startup.png)

## Remaining gates

Claude's independent combined-stack review, merge and any phone/TestFlight delivery remain pending. The source/export audit independently found unsupported-shader and rotated-clip-owner bugs; both were fixed and regression-covered before these captures. Existing terrain-aware foot/pose limits, dynamic image lighting/shadows and sustained mobile memory/frame pacing remain unverified. TestFlight **0.1.0 (59)** is unchanged. [#323](https://github.com/RonildoBraga/lauder/issues/323) remains a separate combat reach task.
