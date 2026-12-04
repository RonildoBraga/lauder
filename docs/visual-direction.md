# Visual direction

## Current prototype

Use a nostalgic isometric presentation with a fixed orthographic camera at 35° downward pitch and 45° yaw. The [sprite-only decision](decisions/0038-sprite-only-presentation.md) replaces the native house renderer: hero, sentries and modular house parts use baked images on depth geometry. Continuous movement, elevation, collision, navigation and cutaway rules remain 3D runtime systems.

Keep simple, readable silhouettes, visible ground contact, clear attack preparation and coherent character/environment colour. Preserve warm sunset outdoors and dark candlelit interiors. Actor tint is an approximation derived from the same authored lighting; preserve readability without allowing warmth to bleed through walls or into the street. Contact/shadow support needs its own validated implementation.

Use the existing greybox shapes, colours and animations to evaluate gameplay. This transition does not commission detailed art, change the story, add visual effects or alter combat. Blender remains the source for geometry and poses; the [asset pipeline](sprite-asset-pipeline.md) owns production and budgets.

The assigned [connected exterior-wall mesh](decisions/0040-connected-exterior-wall-mesh.md) is the editable house form. Modular wall parts refer to its generated runtime/capture pieces, not manually assembled authoring boxes. Real window apertures admit baked light; camera-only seals preserve concealed interiors outside.

## Historical bridge reference

The bridge palette, earlier camera, character silhouettes and rendering budgets belong to the [immutable bridge-era reference](https://github.com/RonildoBraga/lauder/blob/fe92800895f0b20a91addb6d6afd0f616c75c44b/docs/visual-direction.md#historical-bridge-reference). They do not define this prototype's renderer or scope.

### Characters and interface

Earlier squad figures and firearm markers are historical. The [history index](history/README.md) retains their context; current controls and readability requirements belong to the [prototype plan](prototype-plan.md).
