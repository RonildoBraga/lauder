# Desert asset library workflow

The [desert kit decision](decisions/0041-desert-material-library.md) records
the original collection process. The kit now supplies [The Buried Gate](../blender/studies/desert-sanctum/README.md).
Use the game camera for all lighting and material comparisons.

## Select a small coherent kit

The visual target is warm sandstone, wind-shaped sand, monumental architecture and a
small traveller readable throughout the approach. Collect an asset to fill a
named visual gap. Evaluate colour, scale and wear in the opening perspective
view and again at the arch.

The [catalog](../blender/library/catalog.json) owns exact files, authors, licences,
source links, download dates, checksums, map conventions and physical dimensions.

| Purpose | Selected source |
| --- | --- |
| Weathered architecture | Sandstone Cracks |
| Sand surface | Sand 01 |
| Broad disturbed sand | Aerial Sand, including coastal foot and tyre ruts |
| Exposed stone | Rock Boulder Dry |
| Aged fittings | Rusty Metal 04 |
| Coarse travel fabric | Hessian 230 |
| Reusable rock family | Namaqualand Boulder 05, with reduced derivatives |
| Hard midday lighting | Goegap HDRI |
| Warm low-sun lighting | The Lost City HDRI |

The selected originals are CC0 assets from [Poly Haven](https://polyhaven.com/license).
[ambientCG](https://docs.ambientcg.com/license/) is another CC0 source for future gaps.
Other marketplaces require a per-asset licence review before raw files enter this
public repository. Website previews and branding can have different terms. Generate
our previews from approved assets.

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

Keep untouched selected files in `blender/library/sources/`, the prepared catalog in
`blender/library/`, and game files in `assets/buried-gate/`. Large
binaries use Git LFS. Never treat an unresolved LFS pointer as a usable asset.

## Prepare reusable Blender assets

Use metres, ground-level origins, applied transforms, outward normals, UV0 and
documented physical texture scale. Base colour uses sRGB. Roughness, metallic, height
and OpenGL +Y tangent normals are linear data. Preserve supplied non-square dimensions.
Use measured metres to scale UVs.

Keep the 2K source maps and use 1K derivatives for the game.
Increase resolution only when a comparison from the same position shows visible benefit.
Height maps remain authoring references. Normal maps do not change silhouettes or
collisions. Preserve the rock scan and prepare lower triangle-count variants.

Materials, rocks, masks and worlds are marked as Blender assets with catalogs and
tags. Add `blender/library/` through Blender's Asset Libraries preference, then select
it in the Asset Browser. Machine-specific preference paths stay out of Git.

To rebuild prepared assets and GPU previews, verify sources and run Blender.

```sh
./scripts/assets verify
blender --background --factory-startup --python-exit-code 1 --python blender/library/build.py
```

This replaces `catalog.blend`, masks, lighting environments and 1K runtime maps.
It leaves the editable gate scene untouched. Add `-- --no-render` to skip GPU
previews. Preview images go to `.local/asset-previews/`. The
[library guide](../blender/library/README.md) lists paths and conventions.

## Compare changes in the game

Inspect the Asset Browser previews for scale, UVs and normals. The gate exporter
currently maps Sand 01 and Sandstone Cracks through the `runtime_texture`
property. Other catalog materials remain available in Blender. To compare a
supported surface, assign it in the gate scene, set its runtime property, save
and compare it at the same points along the route.

```sh
./scripts/export
./scripts/run --lighting warm
./scripts/run --lighting clear
```

A clamped HDR environment plus an explicit sun limits double-counting of
the source sun disc. Retain the originals and record the direction, strength
and exposure for each preset. The [game export](asset-pipeline.md) uses the
lighting settings saved with the gate.

Check tiling, scale, normal direction, shadows, foot contact and character
readability. Play the mission to catch dressing that blocks the path. Use
`--benchmark 18000` with each preset for a repeatable static startup comparison.
Record build, actual resolution, frame times, load time and memory use with
the workload. Verify Blender viewport, Cycles and game OpenGL use separately.
Keep results in the [prototype plan](prototype-plan.md#gpu-verification).
