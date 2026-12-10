# Direct Blender asset pipeline

This is the contract for the small Linux prototype. Implementation and verified results belong in the [prototype plan](prototype-plan.md).

## One editable source

`blender/prototype/` holds the saved scene and exporter. The scene owns room/doorway geometry, actor shapes/poses, spatial markers and capture camera. The exporter writes `assets/prototype/level.json`, OBJ meshes and PNG images directly; it must not compile, launch or query the runtime to discover geometry.

Visible meshes, simplified collision shapes and navigation inputs derive from that source. Generated files are not another editable map. Keep authoring helpers and original `.blend` data out of runtime resource loading.

## Camera, geometry and images

Use one fixed orthographic capture/runtime camera. Export its basis, scale and units; define the Blender-to-runtime conversion once. The initial visual target is 35° downward pitch and 45° yaw. Any different implemented convention must be recorded explicitly and verified against the same saved camera.

Each environment owner or actor frame needs an image, corresponding geometry, stable identity, transforms and pivot. Sprite UVs derive from that capture projection. Frame selection changes appearance and pose geometry together while world movement remains continuous.

Runtime materials display baked colour without another lighting model. Transparent pixels must not write solid depth. Opaque pixels on the matching geometry use normal depth testing so wall contact and actors crossing do not depend on a single object-sort order. Collision uses simplified shapes, not image alpha or posed visual meshes.

Use a small set of shapes and frames first. Do not copy the old atlas inventory or 112 MiB budget as a new requirement. Record exported image dimensions, mesh counts and loaded resource use before setting a wider budget.

## Export and provenance

`scripts/export` is the intended entry point. Run a separate Blender process against the saved scene, write a fresh output directory and validate the package before publishing. Never overwrite a live artist document.

Record schema version, source identity/hash, relevant exporter/capture settings and output inventory. Keep paths relative. Validate finite coordinates, valid indices, matching frame/mesh/image references, dimensions and supported transforms. Reject missing/inconsistent assets. Do not hand-edit receipts to relabel old images as a fresh capture.

Normal builds consume committed generated assets without Blender. Exporter changes require an actual export check; rendering changes require loaded assets and a rendered comparison, not just a manifest parse.

## First proof

The first package needs one room, a doorway, one hero appearance and one enemy appearance. Prove scale, pivots, ground contact, collision boundaries and front/behind occlusion using the [walkthrough](gameplay-script.md). Further animation coverage, relighting, dynamic shadows, multiple floors and general cutaway authoring follow only if assigned.

Original work is MIT. Third-party assets need source, licence and attribution before entering the package. Retired assets and their terms remain recoverable through [history](history/README.md#authored-material-and-provenance).
