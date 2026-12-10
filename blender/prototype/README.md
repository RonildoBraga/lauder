# Blender prototype

`prototype.blend` is the editable source for the Linux room, doorway, obstacles,
actors, poses, material colours and gameplay markers. All shapes and materials
are original Lauder contributions under the repository's MIT licence. There are
no external textures, fonts, linked libraries or character assets.

Edit and save this file in Blender. From the repository root, run:

```sh
./scripts/export
./scripts/run
```

The exporter opens the saved source in a separate headless Blender process and
produces `assets/prototype/level.json` and coloured meshes in `meshes/`. It never
renders sprites, calls the game/compiler or saves changes to the source. A failed
export preserves the previous package. A completed export replaces only a known
generated package; unrelated files, directories or symlinks stop publication.
Use `./scripts/export --output path/to/fresh-directory` for an independent export.

`create.py` records how the original simple scene was made. It is **not** part of
normal export. Its explicit `--replace` option deliberately resets the saved
source, so ordinary scene edits must never invoke it.

## Authoring contract

- Coordinates are metres: Blender `(x,y,z)` maps to runtime `(x,z,-y)`.
- The scene's `camera_pitch`, `camera_yaw` and `camera_vertical_size` properties
  own the fixed orthographic camera. Geometry export is independent of its view.
- `Room` contains static visual meshes. The `collider` flag exports an axis-aligned
  world bounding box; `cutaway` identifies upper foreground pieces the runtime can
  hide while inside. These flags do not modify the saved geometry.
- `Gameplay` contains `hero_spawn`, `enemy_spawn`, `goal` and `exit` markers. Goal
  and exit have authored radius properties. Scene `walk_min`/`walk_max` and
  `room_min`/`room_max` define the bounded walking area and interior.
- `Hero` and `Enemy` contain parented primitive actor meshes with saved keyframes.
  Collection `clips` records nine samples: idle, four walk, three attack and guard.
  Export normalizes the root's placement and exports each pose once, facing runtime
  +Z. Runtime rotation follows the actor's facing continuously.
- Actor roots are placement anchors. Animate child meshes; parented, constrained
  or animated roots are rejected so root motion cannot offset the collider.
- Author opaque material viewport/base colours through `material.diffuse_color`.
  The exporter uses the effective material for each evaluated triangle, with
  transformed corner normals. Arbitrary Blender node graphs, textures and
  transparency do not transfer through this prototype contract.

Static vertices already contain world placement. Actor vertices remain local to
the ground-level origin. The bounded OBJ subset contains coloured positions,
unit normals and triangular position/normal indices. It has no projected UVs,
material-image files or sprite atlases. The manifest records source/exporter
hashes, payload hashes, camera properties and pose metadata.

Runtime ambient/directional lighting gives the models their shading. It is an
approximation, not a reproduction of saved Blender lights or Cycles renders.
Pose samples are discrete; skeletal animation and interpolation are not yet
implemented. The game still has one horizontal walking surface, simplified
colliders and no dynamic shadows.

## Verification

```sh
python3 tests/test_export.py
python3 tests/test_export.py --blender
./scripts/check --render --blender
```

Portable checks verify coloured geometry, complete pose coverage, unit normals,
source/payload receipts and the open doorway. The opt-in Blender controls edit
private copies and verify source-derived changes, actor origins/poses, privacy
handling and refusal to overwrite unrelated output. The canonical source must
remain byte-identical. All normal exports are playable; there is no separate
`--geometry-only` mode.

Before committing a source saved through Blender's UI, clear the file-browser
path buffers it can embed, then export again:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/prototype/privacy.py
```

This only clears remembered file-browser directory/filename fields. It preserves
the authored scene and writes the source in a separate Blender process. The full
3D renderer conversion itself does not require editing or resaving the source.
