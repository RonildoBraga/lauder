# Playable house lighting

**Historical native-renderer evidence.** Tracking: [#339](https://github.com/RonildoBraga/lauder/issues/339). Design at that checkpoint: [ADR 0035](../decisions/0035-playable-house-lighting.md). The source-specific preview and TestFlight control below predate the sprite-only direction in [ADR 0038](../decisions/0038-sprite-only-presentation.md); they are not current runtime instructions.

## What is being tested

The existing playable house, exterior sunset and candle-lit cellar, ground and upper floors. Native surface meshes and the existing animated mannequins receive live direct light; the static house also receives precomputed candle bounce. Gameplay, collision, stairs and visibility ownership are retained. Existing sprite paths remain separate comparisons.

Source: the [linked lighting rig](../../blender/lighting/house/README.md), not a second editable house. One 512² indirect map adds 2 MiB. Its source-bound receipt records fixed sampling, disabled daylight/world, complete owner coverage and zero-bounce control. The unchanged 112 MiB aggregate logical allocation gate includes retained images and both lighting maps. Logical bytes do not measure phone memory.

## Verification status

**Installed:** signed Debug **0.1.0 (59.340)**, source `c2163c7`, directly on the baseline iPhone 13 Pro Max. Signature, team, device provisioning and all packaged lighting hashes were verified. The preview reopens into playable house lighting without launch flags; the final fresh readiness report is non-static with an advancing rule clock and no lighting errors. Both pre-existing Documents files remain byte-identical; Preferences had no files before or after. No uninstall, TestFlight change or merge occurred.

The full `./scripts/check` passed: source/resource contracts, producer checks, 18 house mutations, existing room/image controls, Swift formatting, shared scheme build and hosted Swift Testing. Read-only Blender checks also verified relative linking, source immutability and complete owner coverage. A test-script import needed an explicit local path for the standard isolated Python invocation; that correction is tooling-only and does not change the installed binary.

Six rendered Simulator routes passed **40/40 steps and 11,084/11,084 lighting-validated frames**, covering journey/cellar, upstairs pursuit, wall contact, cutaways, recovery and pressure. Those captures exercise the core implementation at `d56cfad`; the later `c2163c7` change adds the cable preview's persistent startup condition, leaving ordinary Simulator behaviour unchanged. All three floors were visited. The final standard check compiles and tests the current source.

Twenty physical still controls cover workshop, upper, cellar, east exterior and a doorway with an outside hero/inside guard. Every render model has explicit no-IBL binding; each enabled candle has an actual shadow component. Actor metadata confirms separate ground/upper/cellar/outside receivers, including different hero and guard zones at the doorway. Central indoor image regions respond strongly to candles (mean absolute RGB differences **30.69–39.16** on removal), while SUN removal changes them only **0.03–0.13**. The outdoor region responds to SUN removal (**71.31**) and is byte-identical with candles disabled. Indoor pairs are not pixel-identical, so this is strong candle/sunset separation evidence, not a claim of mathematically exact raster isolation. The [evidence](playable-house-lighting/evidence.json) records exact regions, actual component states and limits.

Two ordinary scripted routes also passed on the physical phone: journey and upstairs pursuit, **12/12 steps and 6,415 lighting-validated frames**. They verify actual movement, stairs, combat, pursuit and floor transitions in the lit renderer. Journey mean/p99 frame intervals were **17.84/42.02 ms**; pursuit **18.67/39.85 ms**. These short Debug runs include instrumentation and initial resource work; they do not establish sustained 60fps, thermal behaviour or memory use. No new human touch/controller acceptance is inferred from scripted input.

The separate native-Mac shadow proof compiled the actual `HouseShadowBlockers` helper. With shadows disabled, proxy and absent captures were byte-identical across 786,432 pixels. With shadows enabled, the invisible proxy matched the opaque caster across 438,876 visible-floor pixels for both spot and fixed-projection sun. Compared with no caster, shadows affected 74,002 spotlight pixels and 54,128 sun pixels. These are native Mac results, not iPhone acceptance.

The first low-sample Simulator pass showed noisy interior shading and an unreadable backlit hero. The final actual 512-sample bake and front-wall workshop candle improve that view. A zero SUN bias experiment introduced exterior acne, so the preview retains the native default bias. Small Simulator contact speckles were not reproduced in the inspected physical captures. The retained neutral diagnostic was genuinely recaptured after scene-builder changes; its PNG/pose bytes remained identical. The saved room's derived reference collection and real 512-sample bake were refreshed with all authored room geometry, UVs, materials, camera and lights unchanged; its JSON/HDR bytes also remained identical. Earlier physical reports retain their original source hashes.

![Physical workshop lighting control](playable-house-lighting/phone-workshop.png)

The image above is deliberately frozen for lighting comparison. The installed game is left in the [normal playable view](playable-house-lighting/phone-playable.png), with movement enabled.

## Reproduce

The commands below require the historical tooling preserved at [native checkpoint `fe92800`](https://github.com/RonildoBraga/lauder/tree/fe92800895f0b20a91addb6d6afd0f616c75c44b). They are removed from current source. Measurements above remain bound to their stated original commits, not to a new run at that later checkpoint.

```sh
./apple/scripts/play --house-lighting
./apple/scripts/house-lighting --views workshop upper cellar outside-east --controls lit no-sun no-candles no-blockers --output .local/house-light-controls
./apple/scripts/playtest outdoor-journey outdoor-pursuit outdoor-wall-contact outdoor-cutaway outdoor-recovery --house-lighting
```

Use fresh capture directories. Each still requires a current readiness record and frozen rule clock. Each gameplay frame checks actual no-IBL, receiver-layer and light-shadow invariants. Static images do not prove navigation or frame pacing. Physical input checks remain distinct from scripted Simulator routes.

## Known limits

The approximation supplies static indirect diffuse colour, live shadowed direct light and fixed floor isolation. It does not provide dynamic global illumination, indirect lighting on animated actors, neutral production sprites, ray tracing or rebakes when doors move. The current camera orientation is required for the invisible physical shadow shell. Multi-floor stair transitions may temporarily enable more candles than a single floor. Sustained phone frame pacing, memory, human controls and visual acceptance remain open after the short scripted checks.
