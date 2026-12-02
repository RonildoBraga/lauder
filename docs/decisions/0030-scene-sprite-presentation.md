# ADR 0030 — Sentry and modular house sprite presentation

**Date:** 1 December 2026
**Status:** Unmerged candidate; original #327 results remain below. The [current plan](../prototype-plan.md) owns subsequent authoring/rendered/review gates.
**Assignment:** The maintainer says “Proceed to use sprites” after confirming that build 59 has only hero/equipment sprites. [Issue #327](https://github.com/RonildoBraga/lauder/issues/327) tracks the implementation and review.

**Later authoring amendment:** [ADR 0031](0031-blender-level-authoring.md) assigns saved Blender level data as the source of house geometry, replacing the editable Swift/snapshot-only direction below. Image/depth ownership and resource ceilings remain applicable. The allocation below is the original `ad03605` checkpoint; the [canonical pipeline](../sprite-asset-pipeline.md#packing-budgets-and-provenance) records the current #329 capture allocation. The [current plan](../prototype-plan.md) owns live review/migration status; this record preserves the #327 capture checkpoint.

**Later decision:** [ADR 0037](0037-native-house-rendering.md) adopts the native sunset/candle renderer for normal Release; sprite/room/candle comparisons remain Debug-only. Original checkpoint results below retain their original source and scope.

## Context

The hero already uses Blender-rendered images on capture-matched depth geometry. Guards remain live mannequins, and the workshop is a face-texture pilot. Extending that appearance must preserve the shared combat clock, open traversal, floor ownership, concealed interiors and independently hidden building sections.

## Decision

Use two explicit actor appearances with the same sampler, renderer, packing, validation and runtime presenter. Preserve the hero's existing fixed scale and six-state capture. Capture the actual orange sentry with its 1.70 m sword and no shield: idle, five travel directions/styles, sweep, thrust and hit. Accepted action phases select pictures; lunge displacement and damage remain simulation-owned. Both guard instances share one immutable resource set, while headings, selected frames and flashes remain per instance. Defeated guards retain their current immediate removal; this adds no death animation or gameplay rule.

Capture each independently visible house part in isolation at the fixed 35° pitch / 45° yaw camera. Reuse captures only for identical dimensions, orientation, material colour and lighting mode; translation is an instance transform. Display the resulting alpha pictures on matching box surfaces using the existing projected UV and depth machinery. Keep the original parent entities responsible for roofs, storeys, openings, gate, caps and room eligibility. The snapshot comes from the actual scene construction, not another hand-maintained level. Native outside ground, spatial attack/focus cues and interface graphics retain their current presentation.

The new default candidate replaces the loaded workshop face atlas with the house sprite family. The original hero-only and workshop comparisons remain Debug controls and cannot load both environment renderers concurrently. Missing or invalid candidate assets block play; no invisible guard or silent live-mesh fallback is acceptable.

## Resource limits and provenance

The hero retains its 128 tier, 2048-pixel maximum page dimension and **32 MiB** logical RGBA ceiling. The new full-state sentry uses the same scale, with a **64 MiB** ceiling; the whole-house family has a **32 MiB** ceiling at the existing 40 pixels/metre environment density. The complete candidate must additionally fit **112 MiB** across one hero, one shared sentry family and the house. The initial 48 MiB sentry estimate failed: its 736 full-scale crops alone require 56.73 MiB, while the lossless packing occupies 58.60 MiB (3.18% waste). The measured family ceiling therefore becomes 64 MiB without increasing the 112 MiB scene ceiling, changing resolution or omitting states. These are development bounds, not measured GPU residency or phone acceptance. The measurements below record the actual packed allocation. Do not reduce the hero, omit real guard states or silently loosen a failed bound.

Generated files have one canonical home under `sprites/atlas/`: existing hero basenames, `enemies/sentry/` and `environment/house/`. Bundle basenames remain globally unique. Recipes and tools stay outside those packaged directories. Normal checks reject missing families, orphaned outputs, stale copies, bad page bytes and aggregate budget drift.

Generalising strict pixel-input tools requires honest new hero and sentry captures. Preserve the saved Blender sources and open artist scene. Compare unchanged hero samples/pixels with the previous capture where expected; never edit old provenance to pretend it used new tools. House images also record their producing tools, exact source geometry and settings. Cross-part shadows or occlusion are excluded so hiding one part cannot leave its shadow painted into another.

## Measured capture allocation

Original `ad03605` captures, preserved in the [dated report](../reviews/scene-sprites.md), produced:

| Family | Captured scope | Pages | Logical RGBA bytes | MiB |
| --- | --- | --- | ---: | ---: |
| Hero | 416 frames, six clips | 3 | 33,482,368 | 31.931 |
| Shared sentry | 736 frames, nine clips | 4 | 61,442,048 | 58.596 |
| House | 74 archetypes, 133 instances | 1 | 16,678,912 | 15.906 |
| Complete candidate | Shared once per family | 8 | 111,603,328 | 106.433 |

The hero refresh reproduced all three previous PNG pages byte for byte; frames, clips and assembly are unchanged. House captures missed the provisional 8 MiB target: this bounded candidate retains 15.906 MiB under the 32 MiB house ceiling and unchanged 112 MiB aggregate ceiling. No scale reduction, state removal or artwork change hides either provisional-budget miss. The original workshop page is retained for Debug comparison but is not loaded alongside the replacement house family.

These figures exclude cached meshes, decoded CPU copies and other engine allocations; they are not measured GPU residency or physical-device performance. Lighting is fixed in the captures. Runtime image relighting and dynamic cast shadows are not supplied by this conversion. TestFlight 59 remains the delivered control, with 3D sentries and the earlier workshop presentation; the new scene-sprite candidate is not merged or deployed.

## Alternatives and consequences

A single whole-building billboard cannot reveal arbitrary rooms, floors or doorway guards correctly. Recolouring the hero sheet cannot supply the guard's longer weapon, missing shield or different attacks. Separate copies of the actor pipeline would avoid one refresh but duplicate the phase and packing rules; the shared two-profile pipeline instead pays for one genuine refresh.

This adds texture allocation and cached render meshes. Fixed camera captures cannot support arbitrary camera orbit or perspective. Layered recoil and unsupported hero poses remain explicitly diagnostic; sprites do not become the collision source. The primitive source colours remain a greybox art baseline, not a new visual-art direction.

## Validation gates

The full standard check passes: actor/house capture and mutation checks, Bundle byte/dimension/uniqueness checks, all-frame actual Stage assembly parity, independent instance/flash/cache tests and hosted Swift Testing. Six rendered routes, ten static captures and normal Release startup also pass; the [verification report](../reviews/scene-sprites.md) records coverage, images and resource measurements. Claude review on the prepared PR remains pending. Simulator results do not establish sustained iPhone performance, authorize a merge or publish a new TestFlight build.
