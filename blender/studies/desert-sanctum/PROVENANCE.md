# Desert Sanctum asset credits

Lauder contributors created the composition, gate, cliff, dunes, traveller,
guardian sculpture and preview renders. The [project licence](../../../LICENSE)
covers their original work. The underlying third-party assets below retain their
CC0 1.0 provenance.

## Stone guardian

The head and upper neck derive from the MakeHuman team's hm08 base mesh.
The sculpt combines the young and old male morphs at 75% and 25%, fits the
result to the guardian's skeletal landmarks and reshapes the face for the stone
carving. The source mesh and targets credit Data Collection AB, Joel Palmius
and Jonas Hauquier. The targets also credit Manuel Bastioni.

MakeHuman's [bundled asset terms](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md#c-the-license-for-the-bundled-assets)
cover the mesh and morphs under [CC0 1.0](assets/makehuman-head/LICENSE.ASSETS.md).
The study includes no MakeHuman application code.

The fitted head is editable in Blender. To reconstruct the earlier head-fitting
step, use the pinned source URLs and SHA-256 checksums in the
[MakeHuman intake record](assets/makehuman-head/PROVENANCE.json). The embedded
`natural_guardian_face.py` reads `base.obj`, `caucasian-male-young.target`
and `caucasian-male-old.target` from `assets/makehuman-head/` beside the
extracted script. These are the only three inputs that step reads from the
intake record. Opening and rendering the saved study requires no download
from MakeHuman.

## Materials, rocks and light

The [desert library catalog](../../library/catalog.json) records the Poly Haven
source files, authors, URLs, checksums and [CC0 terms](https://polyhaven.com/license).
The scene contains the following library assets, including alternate materials
and lighting setups.

| Asset | Creator |
| --- | --- |
| Sandstone Cracks, Sand 01 and Aerial Sand | Rob Tuytel |
| Rock Boulder Dry | Dimitrios Savva and Rico Cilliers |
| Rusty Metal 04 | Amal Kumar |
| Hessian 230 | colormass and Rico Cilliers |
| Namaqualand Boulder 05 mesh and textures | Jenelle van Heerden and Dario Barresi |
| Goegap and The Lost City environments | Greg Zaal |

The saved scene uses a procedural sky. Its alternate worlds use the library's
[luminance-limited HDR images](../../library/environments/provenance.json).
The [erosion, dust and footprint masks](../../library/masks/provenance.json)
are original procedural work by Lauder contributors under the project licence.
