# ADR 0040 — full 3D isometric presentation

**Date:** 10 December 2026. **Status:** accepted maintainer direction; implementation and verification are tracked in the [prototype plan](../prototype-plan.md).

## Assignment

After reviewing a separate Blender desert art study, the maintainer stated in project chat on 10 December 2026 (no public permalink):

> The design looks good, I want to change the approach and go full 3D isometric game without the use the sprites, I think that will make things simpler

This replaces the baked-sprite presentation in [ADR 0039](0039-linux-prototype.md). C++20, raylib, Linux, Blender authoring and the one-room gameplay scope remain in effect. The art study is a visual reference; it is not automatically the next playable level or an approved runtime performance target.

## Decision

Render the actual 3D geometry from a fixed orthographic isometric camera. Export geometry, material colours, normals, local actor poses and simplified spatial data directly from Blender. The runtime supplies lighting, depth testing and continuous actor rotation. Remove sprite captures, atlases, projected capture UVs and pre-rendered heading variants from the active pipeline.

For this small prototype, retain the bounded OBJ-based mesh package and export linear RGB colours from Blender materials. Use directional diffuse and ambient lighting. Export the existing nine poses once per actor and rotate their models at runtime. This avoids adding a new asset library or general engine framework just to remove sprites.

The [asset contract](../asset-pipeline.md) defines the supported subset. Textured/PBR materials, skeletal animation, interpolated poses and dynamic shadows can follow a concrete need; they are not claimed by this conversion. Blender node graphs and offline Cycles renders do not transfer automatically to a real-time renderer.

## Consequences and verification

The camera remains an artistic/gameplay choice, rather than a constraint imposed by baked images. Animation no longer needs eight duplicated heading exports. Geometry, collisions and navigation still share one editable Blender source, with simplified colliders independent of visual detail.

The simpler authoring loop does not make detailed offline art free to render. Model/material complexity, lighting and frame time still need measurements on target hardware. Full 3D presentation also does not add ramps or multiple floors to the current horizontal movement rules.

Re-export the existing room, run the build and behavioural checks, then inspect actual doorway traversal, actor rotation, ground contact and cutaway restoration. Record new evidence separately from the earlier sprite renderer. The original saved scene and the separate art study are preserved. The previous Linux sprite implementation remains at the immutable checkpoint in [history](../history/README.md#first-linux-sprite-prototype).

This decision does not authorise a release or merge of a new PR.
