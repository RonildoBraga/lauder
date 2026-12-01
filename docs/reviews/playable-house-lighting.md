# Playable house lighting

Tracking: [#339](https://github.com/RonildoBraga/lauder/issues/339). Design: [ADR 0035](../decisions/0035-playable-house-lighting.md). This report separates the current preview from the distributed TestFlight control.

## What is being tested

The existing playable house, exterior sunset and candle-lit cellar, ground and upper floors. Native surface meshes and the existing animated mannequins receive live direct light; the static house also receives precomputed candle bounce. Gameplay, collision, stairs and visibility ownership are retained. Existing sprite paths remain separate comparisons.

Source: the [linked lighting rig](../../blender/lighting/house/README.md), not a second editable house. One 512² indirect map adds 2 MiB. Its source-bound receipt records fixed sampling, disabled daylight/world, complete owner coverage and zero-bounce control. The unchanged 112 MiB aggregate logical allocation gate includes retained images and both lighting maps. Logical bytes do not measure phone memory.

## Verification status

Implementation and rendered/device checks are in progress. No phone installation or successful gameplay validation is claimed by this draft.

The separate native-Mac shadow proof compiled the actual `HouseShadowBlockers` helper. With shadows disabled, proxy and absent captures were byte-identical across 786,432 pixels. With shadows enabled, the invisible proxy matched the opaque caster across 438,876 visible-floor pixels for both spot and fixed-projection sun. Compared with no caster, shadows affected 74,002 spotlight pixels and 54,128 sun pixels. These are native Mac results, not iPhone acceptance.

## Reproduce

```sh
./apple/scripts/play --house-lighting
./apple/scripts/house-lighting --views workshop upper cellar outside-east --controls lit no-sun no-candles no-blockers --output .local/house-light-controls
./apple/scripts/playtest outdoor-journey outdoor-pursuit outdoor-wall-contact outdoor-cutaway outdoor-recovery --house-lighting
```

Use fresh capture directories. Each still requires a current readiness record and frozen rule clock. Each gameplay frame checks actual no-IBL, receiver-layer and light-shadow invariants. Static images do not prove navigation or frame pacing. Physical input checks remain distinct from scripted Simulator routes.

## Known limits

The approximation supplies static indirect diffuse colour, live shadowed direct light and fixed floor isolation. It does not provide dynamic global illumination, indirect lighting on animated actors, neutral production sprites, ray tracing or rebakes when doors move. The current camera orientation is required for the invisible physical shadow shell. Multi-floor stair transitions may temporarily enable more candles than a single floor. Sustained phone frame pacing, memory and visual acceptance must be reported independently.
