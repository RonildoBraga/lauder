# Direct Blender 3D asset pipeline

This is the full 3D contract selected in [ADR 0040](decisions/0040-full-3d-isometric.md). Verified results belong in the [prototype plan](prototype-plan.md).

## One editable source

`blender/prototype/prototype.blend` owns room/doorway geometry, actor shapes and poses, material colours, spatial markers and the fixed camera. The exporter writes `assets/prototype/level.json` and OBJ meshes directly. It does not render images or compile, launch or query the runtime. The [Blender guide](../blender/prototype/README.md) defines editing and regeneration.

Visible meshes, simplified collider boxes and navigation inputs derive from that source. Generated files are not another editable map. Keep authoring helpers and the `.blend` file out of runtime resource loading.

## Geometry, materials and camera

Blender `(x,y,z)` maps to runtime `(x,z,-y)` in metres. The scene camera properties supply the fixed orthographic view: currently 35° downward pitch, 45° yaw and a 15-metre vertical view. Exported geometry and material data are independent of the camera. No projected UVs or camera-matched images are required.

The version 2 package uses a bounded vertex-colour OBJ subset: `v x y z r g b`, unit `vn` normals and triangular `f position//normal` records. Linear RGB values come from the effective per-face Blender material's `diffuse_color`. The renderer applies ambient plus directional diffuse lighting, then converts the result to display colour. This deliberately limited material contract does not transfer procedural Blender nodes, image textures, transparency or PBR shading. Author opaque viewport/base colours for the current room.

Static vertices include world placement. Actor vertices are local to a normalized ground-level origin. Each actor has nine sampled 3D poses: idle, four walk samples, three attack samples and guard. Runtime facing rotates the selected mesh continuously, including its normals. There are no directional frame copies, atlases or sprite textures. Pose selection is discrete; skeletal animation and interpolation are future work.

Normal depth testing handles occlusion. The runtime may hide tagged upper foreground walls while the hero is inside the room; their colliders remain active. Collision uses simplified boxes, not material colours or posed visual triangles. Current movement and navigation still use one horizontal plane.

## Export and provenance

`./scripts/export` runs a separate headless Blender process against the saved scene and stages the complete package before publishing. It never saves the source. `--source` selects a saved scene and `--output` selects a fresh destination. A failed export preserves the previous package. Refuse to replace directories containing unrelated files, directories or symlinks.

Record schema/generator version, source identity/hash, exporter hash and output inventory. Keep paths relative. Validate finite coordinates, bounded colours, valid indices, normals and complete pose coverage. Missing, malformed or obsolete packages must fail clearly. The exporter may replace a known version 1 generated package during migration, but the full 3D runtime requires version 2.

Normal builds consume committed meshes without Blender. All normal exports are now playable mesh packages; the old `--geometry-only` diagnostic mode is retired. Saved-source controls edit private copies and check geometry, collision, material colour and actor pose changes while the canonical source remains byte-identical.

## First proof and limits

Use the existing room/doorway route to prove scale, local actor origins, continuous facing, material colours, collision boundaries and front/behind occlusion. The [walkthrough](gameplay-script.md) remains the gameplay acceptance route.

The runtime's simple lighting is not a Cycles reproduction and does not yet cast dynamic shadows. Detailed art, textured/PBR materials, skeletal animation, ramps, multiple floors and general cutaways require their own concrete implementation work. The separate desert art study is not part of this package.

Original work is MIT. Third-party assets need source, licence and attribution before entering the package. Retired assets and their terms remain recoverable through [history](history/README.md#authored-material-and-provenance).
