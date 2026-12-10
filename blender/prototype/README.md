# Blender prototype

`prototype.blend` is the editable source for the Linux room, doorway, obstacles,
actors, poses, lighting and gameplay markers. All shapes and materials are original
Lauder contributions under the repository's MIT licence. There are no external
textures, fonts, linked libraries or character assets.

Edit and save this file in Blender. Then, from the repository root:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/prototype/export.py
```

The exporter reads the saved source in its own process and produces
`assets/prototype/level.json`, `meshes/` and `textures/`. It runs independently
of the game and compiler, and never saves changes to the source. A failed
capture preserves the previous playable package. A completed export replaces only
an existing generated package; unrelated files in its directory stop publication.
Use `-- --output path/to/fresh-directory` for an independent export.

`create.py` records how the original simple scene was made. It is **not** part of
normal export. Its explicit `--replace` option deliberately resets the saved
source to the original layout, so ordinary scene edits must never invoke it.

## Authoring contract

- Coordinates are metres: Blender `(x,y,z)` maps to runtime `(x,z,-y)`.
- The scene's `camera_pitch`, `camera_yaw` and `camera_vertical_size` properties
  own the fixed orthographic camera. The runtime looks from positive X and Z.
- `Room` contains static visual meshes. Their `collider` flag exports an
  axis-aligned world bounding box; `cutaway` identifies the upper foreground
  pieces the runtime can hide while inside. These flags do not modify geometry.
- `Gameplay` contains the `hero_spawn`, `enemy_spawn`, `goal` and `exit` markers.
  Goal and exit have authored radius properties. Scene `walk_min`/`walk_max` and
  `room_min`/`room_max` define the bounded walking area and interior.
- `Hero` and `Enemy` contain parented primitive actor meshes with saved keyframes.
  Collection `clips` records the sampled frames. Headings are eight directions:
  heading 0 faces runtime +Z, heading 2 faces +X. The runtime selects a frame's
  already-oriented mesh and adds actor position, without rotating the mesh again.
  Actor roots are placement anchors: their translation and rotation are normalized
  for capture. Animate the child meshes; parented, constrained or animated roots
  are rejected so root motion cannot silently offset the runtime collider.

Each visual is rendered in isolation using the saved lighting. Its evaluated
triangles are exported with UV coordinates projected by that exact capture camera.
Static OBJ vertices already contain their world placement; actor vertices remain
relative to the ground-level actor origin. The render image supplies unlit colour,
and the corresponding mesh supplies depth. These meshes are separate from the
simplified gameplay colliders.

Actor images are packed into two 1024 × 1152 RGBA8 atlases, each with 72 frames:
eight headings of idle, four walk poses, three attack poses and held guard. World
textures are independently sized up to 1024 × 1024. PNGs contain no local paths.
The manifest records source/exporter hashes, file hashes, camera data and frame
metadata. The current source file is compressed and below 1 MiB.

This intentionally small prototype has one horizontal walkable ground surface.
Collider boxes do not constitute arbitrary triangle collision or a multilevel
navigation system. Baked lighting does not establish dynamic actor shadows.

## Verification

```sh
python3 tests/test_export.py
python3 tests/test_export.py --blender
```

The portable checks independently reproject every exported mesh vertex, inspect
the actual image formats/budgets, verify all animation samples and the open
doorway, and bind the package to the saved source. `--blender` additionally makes
a private edited copy of the saved source, moves a crate, invokes the same exporter
in geometry-only mode, and verifies changed collision **and** visual geometry.
The original saved source must remain byte-identical.
The Blender checks also verify all 72 hero pose/heading combinations retain their
origin after changing the library object's placement, an authored keyed pose edit
is honored, animated roots are rejected, and output publication preserves unrelated
files, directories and symlinks. OBJ checks require a complete unit-normal stream
for the runtime's validated capture-mesh loader.

Before committing a source saved through Blender's UI, clear the file-browser
path buffers it can embed in the file, then export again:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/prototype/privacy.py
```

This only clears remembered file-browser directory/filename fields. It preserves
the authored scene and writes the same source in a separate Blender process.

`--geometry-only` skips rendering for that authoring regression. Its output is
explicitly marked and is not a playable package.
