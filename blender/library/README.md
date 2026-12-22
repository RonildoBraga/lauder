# Desert asset library

This reusable kit supplies [The Buried Gate](../studies/desert-sanctum/README.md).
The editable game scene is independent of rebuilding the catalog.

| File or directory | Purpose |
| --- | --- |
| [catalog.json](catalog.json) | Approved originals, authors, licences, URLs, hashes, map roles and dimensions |
| `sources/` | Untouched downloads for six PBR surfaces, two HDRIs and one scanned boulder |
| [catalog.blend](catalog.blend) | Asset Browser materials, rocks, masks and lighting worlds with embedded previews |
| [masks/provenance.json](masks/provenance.json) | Original erosion, dust and footprint masks under MIT |
| [environments/provenance.json](environments/provenance.json) | Derived HDR environments and catalog sun settings |
| [runtime-textures/provenance.json](runtime-textures/provenance.json) | 1K, 8-bit PNG derivatives with source and output hashes |
| [build.py](build.py) | Rebuilds the catalog and derivatives, optionally rendering previews on a Cycles GPU |

## Use the assets in Blender

Register this directory as an Asset Library in Blender's File Paths preferences.
Open the Asset Browser and choose `Desert`, then `Materials`, `Rocks`, `Masks` or
`Lighting`. Append an asset to make a local editable copy. Linked assets depend on
the library. Keep its directory structure intact so relative image paths resolve.
Pack or relink images before sharing a standalone file.

One Blender unit is one metre. Read each material's `physical_size_m` for the
source tile dimensions. Author UV0 at that scale. The boulders retain their
scanned UVs and ground-level origins. Choose among 10,000, 3,500 and 900
triangles at the intended game camera distance.

Base colour uses sRGB. Roughness, metallic, masks, height and OpenGL +Y
tangent-space normals are non-colour data. The erosion and dust node groups
supply tileable patterns. The boot-print pair is a 0.6 × 1.2 m stamp.
These are authoring helpers. The gate's footprints are modelled in the sand.

## Lighting

`DS_clear` uses Goegap and `DS_warm` uses The Lost City. The derived environments
limit linear luminance to 4 while preserving hue. A separate directional light
supplies the sun. Appending a world only transfers its environment nodes.
Read the world's `lighting_json` property or [catalog lighting settings](environments/provenance.json)
for the sun direction, colour and energy. The `set_lighting` helper in
`build.py` replaces the selected scene's lights.

Sun vectors point toward the sun in runtime Y-up coordinates. Convert
`(x, y, z)` to Blender `(x, -z, y)` and point the Sun's local `-Z` axis in the
opposite direction. The gate has its own scene lighting parameters. Judge
the final result with `./scripts/run --lighting warm` and `--lighting clear`.

## Rebuild the kit

Run from the repository root. Use `./scripts/assets fetch` to restore missing
approved originals, or append `--offline` to require an existing cache.
The fetcher checks hashes before accepting files. Preserve the originals.

```sh
./scripts/assets list
./scripts/assets verify
blender --background --factory-startup --python-exit-code 1 \
  --python blender/library/build.py
```

**The builder replaces the catalog, masks, environments and runtime textures.**
It reads the approved catalog entries directly. Previews are embedded in the
library and saved under `.local/asset-previews/`. A supported Cycles GPU is
required for those renders. Append `-- --no-render` to build without previews.

See the [asset workflow](../../docs/asset-library.md) for adding sources and
the [game export](../../docs/asset-pipeline.md) for publishing scene changes.
