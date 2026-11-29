# Workshop texture pilot — Simulator comparison

**Date:** 30 November 2026. **Agent:** Codex, implementer. **Tracking:** [#306](https://github.com/RonildoBraga/lauder/issues/306), [PR #308](https://github.com/RonildoBraga/lauder/pull/308). **Scope:** [ADR 0027](../../decisions/0027-workshop-texture-pilot.md).

## Source and current result

Runtime source **`588a226`** follows the initial `9f70e24` implementation. The paired images below use matching application source; that checkpoint also includes the fifth native face-partition test. This is a Debug-only one-room experiment. Main/default Release rendering remain live-lit. No merge, TestFlight upload or physical acceptance is implied.

The actual eastern workshop and upstairs stair receive low-contrast floorboards, plaster/stone variation and fixed baked directional lighting. Geometry remains boxes; this is not new environment art. The hero, other rooms, cellar, upper floor, exterior ground, gameplay, collision and navigation sources are unchanged. Existing parent transforms, full bounds, storey groups, cutaway bounds and opacity owners are retained.

The first paired comparison exposed a sharp lighting boundary on a continuous exterior shell. The correction keeps its outside faces and caps live-lit across the entire wall, baking only its room-facing side. The final entrance view below confirms that the outside boundary is gone. This selector is deliberately specific to the current north/south shell, not a general building-paint system. Interior surfaces remain darker than today's live lighting; aesthetic acceptance and colour calibration are still open.

Live-lit workshop, original lossless Simulator capture:

![Live-lit workshop](workshop-live.png)

Baked workshop, same camera, scale and hero pose:

![Baked workshop](workshop-baked.png)

Continuous exterior shell after the face-material correction:

![Exterior lighting retained](entrance-baked.png)

Mid-ramp static fixture, retaining real elevation and cutaways:

![Baked stair and floor depth](ramp-baked.png)

## Capture and texture facts

The one-way native export records **26 actual box pieces**. Blender renders **156 face charts** in a separately generated, saved/reloaded scene. The saved scratch source hash is unchanged before/after. The original mannequin sources and open Blender document are untouched. Two shared SUN lights, Standard/sRGB and the same energies/directions come from the hero recipe. Analytic face extensions avoid transparent TAA edge coverage without moving physical sample locations, repairing alpha or resampling content. Maximum physical-corner projection error is **0.00036247 pixels**.

| Fact | Observed result |
| --- | --- |
| Atlas | One 1020 × 924 page |
| Encoded PNG | 112,971 bytes |
| Logical RGBA | 3,769,920 bytes / about 3.60 MiB, below the separate 8 MiB pilot cap |
| Actual loaded format | `rgba8Unorm_srgb`, 2D, depth/array length 1 |
| Mips | One base level; no generated mipmaps |
| Sampling protection | Four-pixel edge-extruded gutters; opaque chart pixels |
| Density | 40 texels/metre, four-pixel minimum for thin faces |
| Packing | 673,330 content pixels copied unchanged |
| Page SHA-256 | `07bba9d8df514ba9a8a5b7cec104f8e7ae5a01a126907b47220af71510e0b1f3` |

All twelve final screenshots come from six paired static views: workshop, entrance, stair foot, mid-ramp, upper floor and cellar. Each readback records the real initial/current rule clock, unchanged within that fixture. The entrance keeps the roof visible; workshop/stair/upper/cellar contexts apply their existing cutaways. Upper-floor/cellar images preserve their live-lit materials. Static fixtures do not establish input, stair traversal or fade timing.

Original private evidence is retained under `.local/house-pilot/comparison-2`, including `result.json`, with the full check/build logs under `.local/verification/house-pilot`. The four public images are original captures, explicitly tracked with Git LFS because each exceeds 1 MiB.

## Validation and remaining gates

- Portable decoded-pixel/geometry/provenance validation and **13 packing/mutation tests pass**. Effective negatives cover altered pixels/hashes, gutters, nonopaque surfaces, bounds/overlap/density, geometry, axes/lighting and budget.
- Initial standard check passes on `9f70e24`, including the first four native tests; its hosted test phase takes **155.984 seconds**.
- Five native tests now cover actual source-snapshot parity/final stair rotation, original exterior area/bounds/winding, no internal faces, physical face-to-UV mapping, disjoint shell material coverage, shared texture, repeated/concurrent loading, original hierarchy/untouched models, no colliders and matching cutaway/partial-opacity states. The final-source complete standard check passes; its hosted test phase takes **153.257 seconds**.
- The fresh final-source Release Simulator build passes. Its executable contains none of the four pilot flags, and all three canonical house resources match the source payloads byte for byte.
- The final-source ordinary input-driven Simulator route receipts are tracked in the [PR discussion](https://github.com/RonildoBraga/lauder/pull/308), separate from these static views. Initial pre-correction route evidence is retained separately and is not substituted for the final runtime.
- Independent Codex source/visual reviews found and addressed repeated loading and the outside-shell seam. Claude's implementation review is requested with this evidence; no completed Claude review is inferred. Current CI, ordinary-route results and reviewer replies are tracked in the PR discussion.

No baked cross-object shadows or ambient occlusion are used: removable roofs/walls/doors would otherwise leave painted shadows behind. This is a textured directional-shading pilot rather than a complete room lightmap. Shared lights do not establish colour parity, especially with the small view-dependent Principled highlight term. [#304](https://github.com/RonildoBraga/lauder/issues/304) remains separate.

Logical texture bytes are not GPU allocation/residency. The candidate can add presentation children/draw work; no phone rendering savings, sustained frame-rate result or thermal claim is made. [#280](https://github.com/RonildoBraga/lauder/issues/280)/[#281](https://github.com/RonildoBraga/lauder/issues/281) retain broader quality and physical gates. Review this bounded result before expanding to more rooms, props or production art.
