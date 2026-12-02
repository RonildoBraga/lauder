# Sprite production

The [asset pipeline](../docs/sprite-asset-pipeline.md) owns rendering and resource contracts; the [prototype plan](../docs/prototype-plan.md) owns review and delivery status. Saved Blender geometry, rigs and Actions stay in [blender/](../blender). Recipes and reusable capture/packing tools live here; generated runtime image families have one home in [atlas/](atlas).

Run commands from the repository root. Use separate headless Blender processes and fresh ignored output folders. Capture must never save the open artist document or replace source hashes without producing actual outputs.

## Production order

1. Export the canonical saved house as described in the [house guide](../blender/levels/house/README.md).
2. Bake the floor-owned actor tint field from the [linked candle rig](../blender/lighting/house/README.md):

   ```sh
   blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/bake.py -- --output .local/sprite-lighting-fresh --publish
   ```

3. Capture the neutral hero and shared sentry families with the existing compiler and Blender:

   ```sh
   python3 -I -B sprites/scripts/export.py --actor hero --publish
   python3 -I -B sprites/scripts/export.py --actor sentry --publish
   ```

   One soft white capture rig preserves local shape shading. Runtime applies the baked tint field; there are no per-room animation atlases. All existing clips, headings, samples, pivots and capture-matched depth remain. `--sample-only` compiles/samples without rendering and proves no final image or memory budget. `--tier 256` is an unpublished comparison, not a production quality change.

4. Export exact runtime-resolved house presentation geometry and capture each placement with static physical lighting:

   ```sh
   ./apple/scripts/house-pilot --export-sprites --output .local/house-layout-fresh
   python3 -I -B sprites/scripts/house-export.py --layout .local/house-layout-fresh/geometry.json --output .local/house-images-fresh --publish
   ```

   The snapshot command needs Simulator; saved-level export and image baking are headless. The scene reads the retained linked lighting rig, includes the physical house for light transport and exposes only the current part to the camera. Baked pixels retain per-instance visibility/depth metadata. Byte-identical pixel payloads may share rectangles; partial overlaps, altered visible pixels and changed pivots are rejected. Packing can use smaller pages within the 2048-pixel maximum, without resizing or rotating images.

## Validation

```sh
python3 -I -B sprites/scripts/validate.py
python3 -I -B sprites/scripts/test-validate.py
python3 -I -B sprites/scripts/house-validate.py
python3 -I -B sprites/scripts/test-house.py
python3 -I -B blender/lighting/house/validate.py
./scripts/check
```

Portable checks require no Blender/GPU. The standard check also compiles the actor sampler from its own declared sources and runs native startup/gameplay/asset tests. Keep source input graphs stable before final captures; gameplay-only provenance changes do not justify fabricated fingerprints. Preserve failed captures for inspection.

The 112 MiB logical image ceiling measures decoded RGBA page dimensions; PNG size, compressed formats, mesh buffers and actual GPU/process residency are separate quantities. A successful source check or Simulator route does not prove physical controls, lighting/shadow acceptance or sustained phone performance.
