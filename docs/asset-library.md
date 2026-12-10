# Desert asset library workflow

The maintainer accepted this pipeline on 10 December 2026: collect a coherent desert
kit, prepare it in Blender, compare its lighting, and prove the same textured geometry
in the full 3D game. This authoring and rendering assignment preserves the gameplay
route. Implementation and verification status belong in the [prototype plan](prototype-plan.md).

## Select a small coherent kit

The visual target is warm sandstone, wind-shaped sand, monumental architecture and a
small traveller readable from the fixed isometric camera. Collect an asset to fill a
named visual gap. Evaluate colour, scale and wear together at the game camera distance.

The [catalog](../blender/library/catalog.json) owns exact files, authors, licences,
source links, download dates, checksums, map conventions and physical dimensions.

| Purpose | Selected source |
| --- | --- |
| Weathered architecture | Sandstone Cracks |
| Compacted courtyard | Sand 01 |
| Broad disturbed sand | Aerial Sand; includes coastal foot/tyre ruts, not pristine dunes |
| Exposed stone | Rock Boulder Dry |
| Aged fittings | Rusty Metal 04 |
| Coarse travel fabric | Hessian 230 |
| Reusable rock family | Namaqualand Boulder 05, with reduced derivatives |
| Hard midday lighting | Goegap HDRI |
| Warm low-sun lighting | The Lost City HDRI |

The selected originals are CC0 assets from [Poly Haven](https://polyhaven.com/license).
[ambientCG](https://docs.ambientcg.com/license/) is another CC0 source for future gaps.
Other marketplaces require a per-asset licence review before raw files enter this
public repository. Website previews and branding can have different terms: generate
our own asset previews rather than copying those.

## Intake and provenance

```sh
./scripts/assets list
./scripts/assets fetch
./scripts/assets verify
```

Fetch uses only the catalog's pinned URLs, verifies byte size and SHA-256, reuses
verified downloads, and keeps a cache under ignored `.local/`. It does not crawl a
website or silently select newer files. Initial intake also checks official file-index
MD5 values. Add a candidate by reviewing its licence, selecting needed maps, recording
metadata, then verifying files before preparing derivatives.

Keep untouched selected files in `blender/library/sources/`, prepared materials and
scenes in `blender/library/`, and runtime products in `assets/desert-lookdev/`. Large
binaries use Git LFS. Never treat an unresolved LFS pointer as a usable asset.

## Prepare reusable Blender assets

Use metres, ground-level origins, applied transforms, outward normals, UV0 and
documented physical texture scale. Base colour uses sRGB; roughness, metallic, height
and OpenGL +Y tangent normals are linear data. Preserve supplied non-square dimensions.
Scale UVs using measured metres rather than changing object bounds.

Keep 2K source maps and deliberate smaller runtime derivatives for small props.
Increase resolution only when a fixed-camera comparison shows visible benefit.
Height maps remain authoring references; normal maps do not change silhouettes or
collisions. Preserve the rock scan and prepare lower triangle-count variants.

Materials, rocks, masks and worlds are marked as Blender assets with catalogs and
tags. Add `blender/library/` through Blender's Asset Libraries preference, then select
it in the Asset Browser. Machine-specific preference paths stay out of Git.

Build prepared assets and original GPU previews with:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/library/build.py
```

The builder creates `catalog.blend`, a separate `lookdev.blend`, masks and lighting
derivatives. `-- --no-render` skips previews. It preserves the canonical prototype;
these generated library scenes are rebuilt deliberately, so save manual experiments
as separate files. Preview images live under `.local/asset-previews/`.

## Compare lighting and materials

The lookdev scene includes metre-scale references, material samples, grey/chrome
spheres, sand and architecture. Keep the camera fixed for clear/warm comparisons.
Inspect UVs and normals close up, then judge readability at the game view.

HDRIs supply environment colour and reflection. A luminance-clamped derivative plus
an explicit directional sun limits double-counting of the source sun disc. Record
source, orientation, clamp and sun parameters; retain original HDRIs. Real-time
diffuse/reflection approximations are not a pixel-identical Cycles reproduction.

Blender viewport rendering, Cycles device selection and game OpenGL rendering are
separate checks. Render previews on a verified supported GPU. Geometry export and
image preparation still include CPU work.

## Prove the assets in the game

```sh
./scripts/export-library
./scripts/run --assets assets/desert-lookdev --lighting warm
./scripts/run --assets assets/desert-lookdev --lighting clear
```

The version 3 package retains prototype markers, colliders, actors and mission rules.
Static geometry is grouped by cutaway behaviour into self-contained GLBs, avoiding a
separate copy of the same maps for every stone. Actors retain local OBJ pose meshes.
Blender remains the editable authority; generated packages are not another layout.

The supported interchange is opaque metallic/roughness, embedded PNG/JPEG maps, UV0,
normals and tangent space. Unsupported shader graphs and glTF extensions must fail
clearly. Convert a needed surface into supported maps before export. Lighting travels
as explicit metadata: loading GLB alone does not implement PBR, HDR lighting or shadows.

Inspect Blender and game renders for scale, tiling, normal direction, ground contact,
shadows, occlusion and character readability. Run the mission to check that dressing
does not obstruct the route. Record workload, viewport, build, frame times and GPU
memory observations; distinguish loading from steady rendering.

The first kit is ready after both lighting comparisons, a playable textured proof,
saved-source preservation and GPU evidence are recorded in the plan. Enhance the
separate desert study through a new saved version, preserving its original. Later
additions repeat the small loop: need, candidate, provenance, preparation, comparison,
measurement, then keep or reject. Human art-direction feedback remains part of it.

Use `--benchmark 18000` with a selected material preset for a repeatable visible
startup workload. It reports completed GPU time separately from CPU wall time and
records actual resolution. See the [recorded results](prototype-plan.md#gpu-verification)
for the first kit's baseline and limits.
