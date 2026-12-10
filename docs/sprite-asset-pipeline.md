# Direct Blender asset pipeline

This is the contract for the small Linux prototype. Implementation and verified results belong in the [prototype plan](prototype-plan.md).

## One editable source

`blender/prototype/prototype.blend` and its exporter own room/doorway geometry, actor shapes/poses, spatial markers and capture camera. The exporter writes `assets/prototype/level.json`, OBJ meshes and PNG images directly without compiling, launching or querying the runtime. The [Blender guide](../blender/prototype/README.md) defines editing and regeneration.

Visible meshes, simplified collision shapes and navigation inputs derive from that source. Generated files are not another editable map. Keep authoring helpers and original `.blend` data out of runtime resource loading.

## Camera, geometry and images

Use the saved scene's fixed orthographic camera: currently 35° downward pitch, 45° yaw and a 15-metre runtime vertical view. Blender `(x,y,z)` maps to runtime `(x,z,-y)` in metres. Scene camera properties drive both capture and exported metadata; portable tests independently reproject every exported vertex against its UV.

Each environment owner or actor frame needs an image, corresponding geometry, stable identity, transforms and pivot. Sprite UVs derive from that capture projection. Frame selection changes appearance and pose geometry together while world movement remains continuous.

Runtime materials display baked colour without another lighting model. Transparent pixels must not write solid depth. Opaque pixels on the matching geometry use normal depth testing so wall contact and actors crossing do not depend on a single object-sort order. Collision uses simplified shapes, not image alpha or posed visual meshes.

Each actor has eight headings and 72 frame/mesh pairs: one idle, four walk, three attack and one guard pose per heading. Each uses one 1024 × 1152 RGBA8 atlas. Static textures are independently sized. Portable checks cap any image dimension at 2048 and total logical RGBA allocation at 32 MiB. These are package constraints, not measured GPU residency. This bounded coverage does not inherit the old atlas inventory or 112 MiB budget.

## Export and provenance

`./scripts/export` runs Blender against the saved scene and stages the complete package before publishing. It preserves the source and refuses to replace an unrelated output directory. `--source` selects a saved scene and `--output` selects a fresh destination. Never overwrite a live artist document.

Record schema version, source identity/hash, relevant exporter/capture settings and output inventory. Keep paths relative. Validate finite coordinates, valid indices, matching frame/mesh/image references, dimensions and supported transforms. Reject missing/inconsistent assets. Do not hand-edit receipts to relabel old images as a fresh capture.

Normal builds consume committed generated assets without Blender. `./scripts/check --blender` edits a private source copy, moves a crate and proves both mesh and collision change through this exporter while the original remains byte-identical. Its `--geometry-only` export deliberately omits images and is rejected by the playable loader. Renderer changes require loaded assets and a rendered comparison, not just a manifest parse.

## First proof

The package contains one room, a doorway, one hero appearance and one enemy appearance, plus package/exit markers. Prove scale, pivots, ground contact, collision boundaries and front/behind occlusion using the [walkthrough](gameplay-script.md). Walking remains on one horizontal plane; further animation coverage, relighting, dynamic shadows, ramps, multiple floors and general cutaway authoring follow only if assigned.

Original work is MIT. Third-party assets need source, licence and attribution before entering the package. Retired assets and their terms remain recoverable through [history](history/README.md#authored-material-and-provenance).
