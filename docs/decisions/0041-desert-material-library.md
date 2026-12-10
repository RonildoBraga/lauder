# ADR 0041: curated desert materials and real-time proof

Status: accepted by maintainer assignment, 10 December 2026.

The maintainer asked for a methodology to enhance the desert scene with assets used
by 3D artists, then accepted the plan: “sounds like a good plan, proceed until we get
the expected result.” This authorises implementation and scene work, not merging or
replacement of the gameplay scope.

Use a small provenance-tracked CC0 desert kit. Preserve originals, prepare reusable
Blender assets, compare two lighting moods, and prove textured sandstone, sand and
lighting in the existing full 3D runtime. The [workflow](../asset-library.md) defines
intake and acceptance.

Add a bounded version 3 package using GLB and explicit environment/sun metadata.
Keep the version 2 coloured prototype working. Implement material, environment and
shadow behaviour in the renderer; glTF transport alone is insufficient. No sprites
or camera-baked presentation return.

Save the enhanced desert study separately. Blender remains the editable authority;
selected source binaries and portable derivatives use LFS. Document runtime
approximations and measured performance without claiming Cycles parity.
