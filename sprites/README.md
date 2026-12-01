# Sprite tools

The canonical [asset pipeline](../docs/sprite-asset-pipeline.md) defines authoring, capture, coordinates, metadata, depth, budgets and validation. The [prototype plan](../docs/prototype-plan.md) owns implementation/review/delivery status; this directory is a tool entry point rather than another design specification.

Saved rig/Actions stay in [Blender](../blender/animations/mannequin/README.md). Recipes select the [hero](mannequin.json), [sentry](sentry.json) or [house](environment/house.json) appearance. Generated runtime images/manifests have one canonical home in [atlas/](atlas); keep scripts, notes, intermediates and authoring files outside it.

## Actor capture

From the repository root, using the existing Swift compiler and Blender 5.3.0:

```sh
python3 -I -B sprites/scripts/export.py --actor hero --publish
python3 -I -B sprites/scripts/export.py --actor sentry --publish
```

Each run uses a fresh ignored `.local/sprites/` directory. `--blender` chooses the executable. `--sample-only` compiles/samples without rendering and cannot measure final packing. `--tier 256` creates an offline comparison and cannot publish. Use a separate headless process; never save the open artist scene or alter old provenance to avoid a new capture.

## Validation and house capture

```sh
python3 -I -B sprites/scripts/validate.py
python3 -I -B sprites/scripts/test-validate.py
python3 -I -B sprites/scripts/house-validate.py
python3 -I -B sprites/scripts/test-house.py
./scripts/check
```

The portable commands need no Blender/GPU. `./scripts/check` also compiles the sampler using its recipe's own source list before the app build, then runs hosted tests. A successful app build alone does not cover that offline executable.

House captures use [house-export.py](scripts/house-export.py) with the exact runtime-resolved snapshot of the checked Blender-authored level. Follow [house image capture](../CONTRIBUTING.md#house-image-capture) for the verified `house-pilot --export-sprites` bridge and bake commands. The snapshot needs Simulator; saved-level export and part baking run separately headless. No second hand-authored layout or Python matrix resolver is maintained. Preserve source-bound capture failures and validation evidence; Simulator success and page budgets do not establish phone performance.
