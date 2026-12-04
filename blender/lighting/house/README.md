# Baked house appearance and actor tint

`house-lighting.blend` is the retained lighting authority. It links the canonical [`house.blend`](../../levels/house/house.blend) geometry and owns two ground-floor candle spotlights. Edit geometry and gameplay markers in the canonical house; edit candle placement in this linked rig. Export geometry before making fresh affected images. Never save either document from a capture process or alter the open artist scene.

Production uses baked house images, neutral actor images and a small RGB tint field. It does not load the retired native indirect map or recreate the full live candle rig on the phone. The [pipeline](../../../docs/sprite-asset-pipeline.md) owns runtime boundaries and the [sprite guide](../../../sprites/README.md) owns capture order.

## Static physical lighting

`source.py` reads the saved rig and creates disposable geometry in a separate Blender process. The complete physical house remains available to shadow and diffuse rays, including roofs and walls hidden by the gameplay camera. Only the part being captured is camera-visible. Its saved `ld_sprite_id` links the runtime capture to the structural source owner even when their identifiers differ. The matching physical owner is replaced, with world-corner parity checked before hiding it; a remaining coplanar shadow caster fails the capture. Stage objects, presentation helpers and the section-derived sealing cap have explicit nonphysical capture ownership. Unlit captures use a pure emission surface, so candle highlights and shadow patterns cannot appear in the exterior sealing cap. Actors, movable gates and presentation helpers never contribute permanently painted shadows.

The visible connected exterior-wall mesh is the authoring authority. The bake consumes its checked, derived box decomposition, whose union exactly matches that mesh. It excludes the authoring mesh itself so there is only one physical wall volume. Hidden delivery collections do not suppress these disposable bake owners. Door and window apertures remain physical holes; camera-only window seals are excluded from light transport.

The authored sunset SUNs have shadows off for the retained source preview. The **derived Cycles bake enables their physical shadows**, without changing the saved source, to prevent sunlight passing through a closed roof or wall. The receipt records both settings. Candle shadows and bounce use the same saved light positions and colours. Fresh images are captured in their actual world placement, not as independently lit cubes at the origin. Identical pixel payloads may share atlas rectangles; visibility and depth ownership remain per instance.

Lit captures keep AgX and the resolved exposure. Unlit caps/context/cues use Standard, zero exposure and no denoising to preserve declared sRGB colours. Cutaway base tops and doorway jambs use camera-only authored section colour through the lit transform, rather than literal declared sRGB colour; their non-camera surface and every physical blocker remain. Both colour pipelines and derived section owners are checked in the capture receipt.

## Actor tint field

After the checked level export, run from the repository root using the installed Blender executable:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/bake.py -- --output .local/sprite-lighting-fresh --publish
python3 -I -B blender/lighting/house/validate.py
python3 -I -B blender/lighting/house/test-contract.py
blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/test-blender.py
```

The actual saved-owner/coplanar-shadow regression is also available in headless Blender:

```sh
blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/test-capture-blender.py -- --output .local/house-owner-proof-fresh
blender --background --factory-startup --python-exit-code 1 --python blender/lighting/house/test-probe-blender.py -- --output .local/house-probe-proof-fresh
```

After a fresh current-source geometry export, check section readability, unchanged lit-floor transport, alpha/geometry and literal unlit colours:

```sh
blender --background --factory-startup --python-exit-code 1 --python sprites/scripts/test-house-appearance-blender.py -- --layout .local/house-layout/geometry.json --output .local/house-appearance-proof-fresh
```

These Blender-rendered regressions run manually; `./scripts/check` runs portable contracts and Xcode tests without Blender. Record actual headless results separately rather than treating a passing schema/CI check as rendered bake verification.

It checks every current capture owner and compares the ground slab with its saved source, including a deliberately incorrect duplicate-shadow control. The probe control uses the production sampler with a point light at each opposite grid corner to verify both world axes independently of the portable asymmetric-row fixture. The capture control also verifies exact rendered RGBA equality for the unlit sealing cap with physical lights on and off, and a uniform opaque cap colour.

Use a fresh ignored output directory for each bake. `--publish` replaces only generated `apple/sources/content/sprite-lighting.json` and the source receipt. Ordinary validation never bakes, repairs or saves source files.

The ground floor has a 0.5 m grid sampled at 1.05 m above its elevation. Grid origin is the first cell centre; values are row-major, increasing runtime Z then X. Probe UV V0 is low runtime Z, so the PNG decoder's top-first rows are reversed before storing these world rows; X order is unchanged. A white diffuse probe receives direct and indirect lighting, then AgX converts its linear image to display RGB. These bounded RGB values are **approximate colour multipliers**, not lux, directional lighting or physical relighting. The source receipt records the convention and actual render settings. A separate outdoor probe supplies the exterior multiplier.

Only one temporary probe plane exists at a time. It casts no shadow and is invisible to diffuse, glossy, transmission and volume-scatter rays, so it cannot change transport through the house. It is removed before the next floor is sampled. Invalid cells cover missing floors and walls. Runtime uses existing collision/room/floor rules to reject cross-wall interpolation, and preserve a minimum readable actor tint.

The saved sources and generated data follow the repository MIT licence. Source-bound controls and phone acceptance remain separate from a successful bake or schema check.
