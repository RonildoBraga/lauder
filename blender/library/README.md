# Desert asset library

This is a small, reusable kit for the desert study and a separate material proof of the one-room game. It does not replace [the canonical prototype](../prototype/README.md). The source manifest, generated Blender library and game export are separate layers.

| File or directory | Purpose |
| --- | --- |
| [catalog.json](catalog.json) | Approved original assets, authors, licences, exact download URLs/hashes, map roles and physical dimensions |
| `sources/` | Untouched approved downloads: six PBR surfaces, two HDRIs and one scanned boulder |
| [catalog.blend](catalog.blend) | Asset Browser library: six materials, three boulder LODs, three original masks and two lighting worlds, with embedded previews |
| [lookdev.blend](lookdev.blend) | Editable textured comparison scene using the existing room, doorway, actors and gameplay markers |
| [masks/provenance.json](masks/provenance.json) | Original erosion, dust and footprint masks; MIT; linear data |
| [environments/provenance.json](environments/provenance.json) | HDRI lighting derivatives and the matching explicit-sun recipes |
| [runtime-textures/provenance.json](runtime-textures/provenance.json) | 1K, 8-bit map derivatives used by the lookdev scene, with original and derivative hashes |
| [build.py](build.py) | Reproducible kit and lookdev initializer; also renders previews on a supported Cycles GPU |
| [export.py](export.py) | Saved lookdev scene → bounded version 3 game package |

## Use the assets in Blender

Register this directory as an Asset Library in Blender's File Paths preferences. Open the Asset Browser and choose the `Desert` catalogs: `Materials`, `Rocks`, `Masks` and `Lighting`. This registration is a workstation preference, not a repository setting; the scripts do not save global Blender preferences.

Append an asset to make a local editable copy. Link when you deliberately want the asset to remain dependent on the shared library. Keep the complete library directory together: images use relative paths. For a standalone scene outside this repository, pack its resources or deliberately copy/relink the images before sharing it.

The six materials are sandstone cracks, compacted sand, aerial sand, dry eroded rock, rusty metal and hessian cloth. The aerial-sand source includes larger coastal ruts as well as ripples; it is not a pristine dune scan. Select surfaces for the required appearance and scale rather than their names alone.

One Blender unit is one metre. Each material's `physical_size_m` property records the source tile width/height. Author UV0 at that scale; the lookdev boxes use world-metre planar UVs and the rocks retain their scanned UVs. Apply any deliberate object scale before exporting. A one-metre cube, half-metre cube, 18% grey sphere and chrome sphere provide size and lighting references in the lookdev scene.

Use base colour as sRGB. Roughness, metallic, masks, height and tangent-space normals are non-colour data. Normal maps use OpenGL +Y. The game consumes standard opaque Principled base colour, roughness, metallic and normal inputs. Source height maps remain available for deliberate authoring; adding displacement or arbitrary procedural nodes does not make them transferable to the game.

The boulder assets have ground-level origins and 10,000 / 3,500 / 900 triangles. They are LOD derivatives of one credited scan. The four placed lookdev boulders are scale/rotation variations of that scan, not four independent scanned models. Choose the detail level at the actual game camera; the proof uses LOD1.

The three mask assets are reusable image node groups. Erosion and dust are tileable coverage patterns; the boot-print pair is a non-tileable 0.6 × 1.2 m stamp. They are authoring helpers, not automatically exported material layers.

## Lighting and camera comparison

`DS_clear` uses Goegap; `DS_warm` uses The Lost City. Each world uses a derived HDR environment whose linear luminance is limited to 4 while preserving hue. Its bright sun is replaced by an explicit directional light aligned with the brightest source region. The originals remain unchanged. This is a controlled lighting approximation, not a radiometric reconstruction.

Appending a world transfers its environment nodes. A World asset does **not** carry a scene's Sun object. Read the world's `lighting_json` custom property or [the lighting recipes](environments/provenance.json), then use the corresponding sun direction, colour and energy. `build.py` exposes `set_lighting(scene, recipe, world)` for scripted application; it deliberately replaces that scene's existing lights. The helper changes scene settings but never saves device preferences.

Directions in a lighting recipe are runtime Y-up vectors pointing **toward** the sun. Convert `(x, y, z)` to Blender `(x, -z, y)` and point the Sun's local `-Z` axis in the opposite direction. Environment rotation is zero in both supplied presets. Their environment strength is 0.45, exposure is zero, and the explicit sun energy is 2.2 for clear or 1.8 for warm.

The comparison camera is orthographic, 35° downward pitch and 45° yaw, targeting runtime `(0, 0.15, 1)` metres. Its vertical view is 15 metres. At 1280 × 800, Blender's landscape `ortho_scale` is therefore 24 metres; the runtime's orthographic size is 15. The camera conversion is Blender `(x, y, z)` → runtime `(x, z, -y)`. Blender previews use the Standard display transform; the runtime uses Reinhard highlight compression followed by sRGB conversion. Both presets have zero exposure. Offline/realtime shading and tone mapping therefore produce different final lighting.

## Rebuild and export

Run these commands from the repository root. Normal use of the committed game package does not require Blender or a download.

```sh
./scripts/assets list
./scripts/assets verify
```

Restore missing approved originals with `./scripts/assets fetch`; use `--offline` to require the existing local cache. The fetcher verifies hashes and refuses to silently replace modified originals. New sources require a reviewed catalog entry and licensing record.

**The builder overwrites `catalog.blend`, `lookdev.blend` and their generated masks, environments and runtime textures.** Save manual artistic edits to a separate `.blend` before rebuilding. The canonical prototype and separate desert study are not build outputs.

```sh
blender --background --factory-startup --python-exit-code 1 \
  --python blender/library/build.py
```

This creates the library, embeds Asset Browser thumbnails and writes preview images to ignored `.local/asset-previews/`. It selects a supported Cycles GPU backend for the process and refuses a silent CPU render fallback. To regenerate sources without rendering, append `-- --no-render`; those newly generated library assets will not receive rendered thumbnails. To rebuild only the lookdev scene from an existing library, append `-- --lookdev-only`.

Export the saved lookdev scene without rebuilding it:

```sh
blender --background --factory-startup --python-exit-code 1 \
  --python blender/library/export.py
./scripts/run --assets assets/desert-lookdev --lighting warm
./scripts/run --assets assets/desert-lookdev --lighting clear
```

The exporter reads the saved source without modifying it, stages the output and validates the GLB contract before replacing its own generated package. Static material groups use embedded maps; the existing local actor poses and gameplay metadata remain part of the package. Normal depth rendering, collision and navigation remain separate responsibilities.

The original maps are mostly 2K. The lookdev scene uses explicitly recorded 1K, 8-bit PNG derivatives to bound game payload size. Do not resize or overwrite the originals in `sources/`. The library retains the original maps for later close-up work; the runtime derivative size is a deliberate choice for this fixed camera, not a universal asset quality rule.
