# The Buried Gate asset credits

## Isometric concept

[The Buried Gate — Isometric](the-buried-gate-isometric.png) was generated for
Lauder with OpenAI image generation. It draws on a render of the project's
twin-guardian scene and a preparatory painting informed by a user-supplied
desert reference. It is included as a visual guide and packed into the Blender
file as a reference image. It is separate from the scene's surface textures.

## Blender scene

Lauder contributors created the composition, gate, canyon, dunes, traveller,
sentry, armour, weapons, package, heraldry, fire, atmospheric effects and
lighting. The [project licence](../../../LICENSE) covers the original modelling
and scene work.
The third-party assets below retain their CC0 1.0 provenance.

The head and upper neck derive from the MakeHuman team's hm08 base mesh.
The sculpt combines the young and old male morphs at 75% and 25%, fits the
result to the guardian's skeletal landmarks and reshapes the face for the stone
carving. The source mesh and targets credit Data Collection AB, Joel Palmius
and Jonas Hauquier. The targets also credit Manuel Bastioni.

MakeHuman's [bundled asset terms](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md#c-the-license-for-the-bundled-assets)
cover the mesh and morphs under [CC0 1.0](assets/makehuman-head/LICENSE.ASSETS.md).
The scene includes no MakeHuman application code.

The fitted heads are editable in Blender. The original fitting used
`base.obj`, `caucasian-male-young.target` and `caucasian-male-old.target`.
The [MakeHuman intake record](assets/makehuman-head/PROVENANCE.json) gives
pinned sources and SHA-256 checksums. The saved scene needs no MakeHuman download.

## Materials, rocks and light

The [desert library catalog](../../library/catalog.json) records the Poly Haven
source files, authors, URLs, checksums and [CC0 terms](https://polyhaven.com/license).
The current cliff shader uses Sandstone Cracks. The file also retains packed
maps from the earlier material study. The cliff geometry, sand surface and
footprints in the current composition were modelled for Lauder.

| Asset | Creator |
| --- | --- |
| Sandstone Cracks, Sand 01 and Aerial Sand | Rob Tuytel |
| Rock Boulder Dry | Dimitrios Savva and Rico Cilliers |
| Rusty Metal 04 | Amal Kumar |
| Hessian 230 | colormass and Rico Cilliers |
| Namaqualand Boulder 05 mesh and textures | Jenelle van Heerden and Dario Barresi |
| Goegap and The Lost City HDRIs | Greg Zaal |

The game draws on the library's [prepared maps](../../library/runtime-textures/provenance.json)
and [HDR environments](../../library/environments/provenance.json). Clear uses
Goegap and warm uses The Lost City. The game sun settings live with the scene.

The Cycles composition uses a cool sky colour, directed lights and local dust volumes.
The packed [erosion, dust and footprint masks](../../library/masks/provenance.json)
are original procedural work by Lauder contributors under the project licence.
