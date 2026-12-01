# Full-house shell migration

Tracking: [#337](https://github.com/RonildoBraga/lauder/issues/337). Design: [ADR 0036](../decisions/0036-house-shell-authoring.md).

## Scope and baseline

The starting point is `f148a946c7dc958ab328e0c6540facb6e6d4a8a5`, the check-passing full-house lighting branch. The canonical saved house has a shared 20 × 9 metre interior footprint at cellar, ground and upper levels, two stair connections, four saved floor views and stable visual/semantic ownership. The current signed phone preview remains build 59.340; this task does not deploy a new app.

The migration replaces manual structural assembly with explicit authoring controls and generated sections. It preserves the runtime box/section representation. The existing room proof remains a separate comparison; the full house is the new assigned source migration.

## Implementation

`shell.py` constructs 136 structural/semantic box pieces from shared house references, including wall runs, slabs around stair holes, the roof, hall frame/portal and linked cutaway bounds. Generated boxes retain their stable IDs, parents, materials, render flags and visibility ownership. All 153 visual meshes and 180 runtime nodes remain; this simplifies authoring rather than draw cost. Props, lights and stairs keep their existing sources.

The session-only `edit.py` exposes internal partition height and hall opening width, followed by **Update house shell**. Footprint, storeys, exterior openings and stairs are fixed references. Unsupported transforms, malformed meshes, linked mesh aliases or invalid controls fail preflight before output changes. Export refuses stale controls, producer or generated geometry; it never updates or saves the artist document. Source dimensions come from the construction plan; saved bindings retain identities and bounded Float32 precision corrections, not a replay of old exported geometry.

## Source verification

| Artifact | SHA-256 |
| --- | --- |
| Saved house | `3d2be1697b1ee68b975317328ca4d18abb0ece049a204cb321e82f181c9acd6c` |
| Shell producer | `d5483bf3f25550ed6732f2b82eadea9ec2ca2ee78973ad177addce2c8ed0510c` |
| Runtime world | `a18d57c0f17d91944bc0175a2c521f708018d199cb74994104a2b87f01521663` |

The genuine saved-source export preserves the world and candle-pilot JSON byte for byte against `f148a94`. The portable source verifier and all 11 level tests pass. The final canonical source passes **19 shell tests**, a **cold-process UI smoke** and **49 exporter/source checks**. Independent scratch controls cover exact baseline export, both supported edit/update/revert paths, full reconstruction of all 136 managed boxes, material/owner preservation, all four floor views, geometric opening/slab/stair coverage, stale-export refusal and invalid-edit atomicity. Cold-process UI loading and repeated registration exercise the actual operator without loading an unrelated add-on. Tests preserve the canonical source and never drive the open artist document.

## Dependent capture refresh

The fresh actual Simulator geometry snapshot preserves all **131 instances** and canonical digest `13ac98271bc530474133cdaa785a49741cd84ae65b67f8d6413377fd8f7bb495`. A genuine **58-frame house capture** and **512-sample indirect bake** refresh their source receipts. The bake covers 124 owners, 84 receivers, 220 parts and 1,104 blocker triangles; its zero-bounce control passes.

All 12 retained PNG/HDR outputs are byte-identical to the baseline, as are the house lighting geometry and world exports. Source/provenance receipts change; no texture or geometry refresh is simulated by stamping hashes. All six related sprite/house/lighting validators pass. Combined declared texture allocation remains **117,414,144 / 117,440,512 bytes**. Actor, room, candle and workshop outputs retain their original source-bound evidence.

## App verification and review

The full `./scripts/check` passes, including portable contracts/mutations, privacy, formatting, Xcode build and hosted Swift Testing (166.789 s native-test interval). Four input-driven house-lighting routes pass: journey, upstairs pursuit with a live guard, sustained wall contact and exterior cutaway/restoration. They complete **32/32 steps and 9,589 lighting-validated frames**, preserving both stair connections and outside interior concealment.

The retained scene-sprite journey and pursuit also pass: **12/12 steps and 6,701 frames**, with actual actor/house image resources and depth bindings verified. Across both paths, six routes complete **44/44 steps and 16,290 frames**. Sprite grip measurements remain hidden-reference checks, not proof of image-hand alignment.

Claude review is requested on the prepared PR and remains pending. No merge or deployment is assigned. Source checks, static capture parity and rendered gameplay establish different results; live UI Undo and sustained physical-device performance are not tested by the scratch suite. The open unsaved artist document is preserved.
