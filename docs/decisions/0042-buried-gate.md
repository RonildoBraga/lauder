# ADR 0042 — Start at The Buried Gate

## Maintainer decision

The maintainer directed the change in project chat, without a public permalink.

> commit everything and delete the old scene and everything else that is no longer relevant. This is now where the game should start and the old place where the game used to start should be deleted

## Scope

Use [The Buried Gate](../../blender/studies/desert-sanctum/README.md) as the only
playable scene. This supersedes the separate study and parallel scene packages
in [ADR 0041](0041-desert-material-library.md). Keep the reusable catalog, its
source records, the isometric concept and the full 3D Linux runtime. Retire
the earlier starting area, its material comparison scene and their exports.

The existing short mission now runs between the traveller's footprints and
the guarded arch. Keep a single walkable surface and a fixed isometric view.
The [asset pipeline](../asset-pipeline.md) describes the shared export and the
[prototype plan](../prototype-plan.md) tracks its verification.
