# Visual direction

## Current prototype

The current house seeks nostalgic isometric readability with a fixed orthographic camera at 35° downward pitch and 45° yaw. The maintainer selected the native sunset/candle view from build 60 for normal Release ([ADR 0037](decisions/0037-native-house-rendering.md)): simple 3D surfaces and animated basic rigs, with continuous movement/facing and clear room cutaways. Pre-rendered eight-direction actor and modular-house images remain a Debug comparison. Collision, elevation, navigation and cutaway policy remain runtime systems.

The [Blender-authored house migration](decisions/0031-blender-level-authoring.md) changes content authoring, not the chosen gameplay or artwork: one saved level exports the layout, visual hierarchy, simple collision volumes and room/section markers. The [asset pipeline](sprite-asset-pipeline.md) is the current production contract; the [plan](prototype-plan.md) distinguishes this candidate from the delivered TestFlight control. The older workshop texture preview is a separate Debug comparison, not a second authored world.

Prioritise readable silhouettes, visible ground contact, clear attack preparation and a coherent colour match. This bounded source/export contract supports primitive opaque colours and unlit materials; arbitrary texture/shader graphs, artistic polish, terrain-aware feet and sustained phone performance remain separate work. No frozen-world palette or finished campaign identity is established by the house experiment.

## Historical bridge reference

**Original decision:** A minimalist low-poly frozen world, chosen by the maintainer on 20 November 2026 to replace Death's Door as the reference. The bridge moves to it in small steps from today's greybox, keeping gameplay readable throughout, and the colours, angles and sizes below are starting values, tuned in the Simulator and on the phone.

All sections below preserve that bridge-era direction, including its palette, camera, pawns and budgets. Their present-tense language describes the original prototype, not the current house. Linked assets remain at their immutable checkpoint after the [approved cleanup](legacy-cleanup-review.md); the [history index](history/README.md) explains recovery. These notes do not authorize restoring retired systems or starting art production.

## The direction

**Quiet, cold, sparse and legible.** The world is frozen: rivers and the sea lie under ice, and most of the land is buried under snow. Most of the screen is flat white ground, with a few structures and landmarks on it. Simple geometry, a small palette, long shadows and carefully placed objects make the world distinctive, rather than detail or graphical complexity.

Every object earns its place by helping the player read the route, the story or a danger.

## References

The maintainer's reference images show:
- a snowy cabin among pines, with a trail of footprints to a small hiker;
- an icebreaker cutting a dark channel through white sea ice;
- a desert petrol station drawn in flat shapes beside a road with power poles;
- tiny figures beside tall faceted rock pillars on pale ground.

They share these qualities:
- **Empty ground is most of the picture,** usually seventy to ninety per cent of the frame. The emptiness carries the mood.
- **Objects come in small clusters,** and the detail thins out around each one.
- **The palette is small:** one dominant neutral for the ground, one shadow colour, and one or two accents used sparingly.
- **Shading is flat or faceted,** without realistic textures. Forms read through their silhouettes and the faces that catch the light.
- **Shadows are part of the drawing:** long, crisp, diagonal and tinted.
- **People are tiny,** and a single strong colour makes each one findable.
- **Small marks tell the story:** footprints, smoke, a broken channel through ice.
- **The camera is high and distant,** with a long lens and weak perspective, close to a diorama.

Lauder takes the mood and the methods, not the drawings: all geometry, colours and materials are original. It leaves out the ink outlines and stippling of the cabin and the icebreaker. Those are hard to do well in RealityKit and add geometry to everything outlined, and the petrol station and the rock pillars show the same mood without them.

## Geometry and composition

- Faceted low-poly forms with flat shading and hard edges, with at most one chamfer on large forms.
- Silhouette before detail. Nothing smaller than about 30 cm, except scattered debris.
- Snow sits on top faces as its own slightly rounded cap, 5 to 30 cm thick, in the snow colour.
- Built forms are straight and square. Natural forms, such as drifts, ice ridges and rocks, are irregular faceted lumps.
- Landmarks stay recognisable: the bridge towers' twin pointed arches, the cable fans, a half-buried skyline.
- Most of the screen stays empty. Detail gathers around landmarks and story moments, and thins out between them.
- The walking surface stays clear and readable, with clutter at edges and corners. Feet and ground contact stay visible.

## Palette

One shared set of colours serves every level and model. At least 80% of the screen is neutral; accents appear only where they mean something: the party, things to use, threats, and one or two story props in a place.

| Colour | Value | Use |
|---|---|---|
| Snow | `#ECE9E2` | Deck, ground, roofs and snow caps; slightly warm, so it separates from ice |
| Shadow | `#A9B7C6` | Blue-grey colour of the shadows baked into the snow, such as the towers'; lit by the level's lights |
| Ice | `#D3DFE6` | Frozen river and sea; cooler than snow, so it reads as not the route |
| Ice ridge | `#8FA5B3` | Cracks, pressure ridges and floe edges |
| Open water | `#23343F` | Rare channels of dark water, the strongest dark in the world |
| Stone | `#B7AC9D` | Towers, piers and old masonry |
| Weathered stone | `#857B70` | Bases, rubble and debris |
| Ink | `#36414B` | Railings, cables, poles and window holes, which read as line work |
| Rust | `#A65A43` | Accent: barriers, signage, an occasional vehicle |
| Faded teal | `#5E7C80` | Accent: vehicles and old paintwork |
| Mustard | `#B69A5A` | Accent: taxis and warning paint |
| Amber | `#E2A64B` | Things to use and the leader's ring; kept clearly apart from Laura's orange |
| Skin | `#D9A27E` | The party's heads and faces: one tone for all three, chosen on 25 November 2026 |

The party keeps its colours: Miki `#40A696`, Laura `#E69C4A` and Tom `#6182CF`. Their pawns add Ink for Miki's hair and Tom's beanie, and Snow for Laura's hood rim and Tom's pompom. Hostiles are dark red, `#7A2E2A`, the only red figures on the ice. The bridge environment pass uses `#A9B7C6` as the baked shadow material's base colour, replacing the earlier neutral `#CBC9CA`. These are sRGB palette values, converted to scene-linear values in Blender. The lights change their displayed appearance; the palette is not a sampled screen-colour or phone performance claim.

## Materials

- One Principled BSDF per palette colour, with roughness 1, metallic 0 and no specular sparkle.
- Every level and model uses the shared palette materials, so a colour changes in one place. A new colour joins the palette before anything uses it. A shared palette library in Blender comes with the first kit models; until then each file's materials take the palette's values.
- No textures, apart from baked ambient occlusion where contact needs it.

### Robot blockout palette

The rejected first robot blockout used asset-specific matte materials from the earlier [dark armed concept](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/robot/README.md). Its Principled BSDF materials have roughness 1 and metallic 0, with no emission or textures. The palette remains a reference for the [bulkier proportion studies](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/robot/bulk-studies/README.md); C is now selected for a new [heavy-walker form study](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/assets/spider-bot-heavy/README.md), with A retained for a possible later different-weapon variant. These colours apply to the robot's own materials; the existing world palette remains as listed above.

| Part | Base colour |
|---|---|
| Armour | `#30343E` |
| Slate facets | `#4B5260` |
| Joints and muzzles | `#151D24` |
| Burgundy face | `#662E30` |
| Pale sensor | `#E9DFCA` |

## Light and shadow

- One sun for the whole game: warm white, 25° to 35° high, from the south-west, so that shadows fall towards the top right of the screen. The sun's direction never changes within a level, so shadows are a consistent part of the composition.
- A cool fill from the opposite side, so that shadows read blue-grey, not black or neutral grey.
- The shadow covers the camera's view, about 70 to 90 m, and must stay crisp enough on the phone.
- A landmark that fades while it hides the party casts no live shadow. Its shadow is baked into the ground in Blender, where the sun throws it, so it never fades; it does not darken the people who walk through it.
- Baked ambient occlusion grounds vehicles, drifts and tower bases.

## Camera and scale

- A high three-quarter view along the route, rather than a strict isometric one, with the selected camera B's 22° lens and a view about 51.8° down.
- Camera B's offset is `[0, 56, 44]` in game coordinates: 56 m above and 44 m behind its target, about 71.2 m away. The maintainer selected it on 23 November 2026 after comparing it with the previous `[0, 50, 42]`, 20° framing in Simulator. It shows about 20% more width at the target and makes characters smaller. The intended character-size range of 15 to 25 points on the baseline phone remains a readability target, not a new physical measurement. The camera keeps its height, above the towers' tops, and comes closer through its lens rather than by moving lower. In a fight, or while the right stick aims, the lens narrows to 70%, 15.4° ([ADR 0007](decisions/0007-aiming-and-shot-feedback.md)).
- The view looks straight along the bridge, so pushing up walks towards Manhattan. Diagonal views may suit open areas later.
- Tall landmarks, such as tower tops and buildings, fade to a see-through ghost while they come between the camera and the party, so the player still sees what is in the way. The ghost is unlit, in each part's own colour, since a lit see-through landmark that fills the screen costs the phone's GPU too much.
- World markers, such as the leader's ring, order rings, the refusal cross, the aim marker and the [lock](decisions/0020-lock-on.md)'s red ring, keep a readable size on screen: a camera that shows more of the ground draws them larger, as the [architecture](architecture.md#rules-and-presentation) sets out.
- The strategic-guard branch places the leader disc, assisted target disc, lock ring, companion order rings and DEBUG destination discs at one shared height above the baked tower shadows. Their undersides must remain visible in both sun and shadow; the upright refusal cross keeps its separate placement.

## Characters and interface

- The party are pawns, which the maintainer chose on 25 November 2026 from a [game-scale mock-up sheet](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/party/README.md): in play they are only about 18 points tall on the phone.
  - All three share one body, under 300 triangles: a tapering eight-sided body with shoulders, a round head and a soft contact shadow.
  - One strong colour per person and their headwear tell them apart: Miki's dark hair, Laura's hood with its Snow rim, and Tom's dark beanie with its Snow pompom. Their faces share the Skin tone.
  - Miki's hair and Laura's hood sit behind their faces, so the bare face shows which way they look.
  - No rigging is needed at this size. Each pawn bobs once a step, rocks from side to side and leans into its movement. The leader's [dodge roll](decisions/0019-dodge-roll.md) tumbles the whole figure. Hostiles keep their own models.
- The interface is light and small, so the world stays the subject: frosted panels with ink words. The status panel keeps to the essentials: the party and its formation, a new objective or line for a few seconds, and a threat or the state of the weapon in hand while they matter. The pause menu's Status panel choice hides or shows it with controller, keyboard or touch; release guidance stays visible when the panel is hidden. A compass at the top centre points to the next goal with its distance. A controller's or keyboard's controls that apply show in one strip at the bottom, and the touch buttons are frosted too. The [touch contract](touch-controls.md) owns targeting and order-menu behaviour.

The historical [strategic-guard prototype](strategic-guard.md#earlier-mandatory-prototype) used the accepted C model with sensor, side-coupling and reactor feedback to show which contribution succeeded and whether the reactor was open. Those sequence-specific review requirements are superseded by the [current eye, leg and grenade rules](robot-eye-legs-grenades.md). Motion and brief words must carry the current rule as well as colour, with attack preparations readable at the gameplay camera distance. No red line reveals the guard's exact aim. This does not require a new character or enemy art pass or establish verified phone results.

## The bridge in the frozen world

Snow has buried the bridge's road, everything left on it and the frozen East River alike: a flat white plain at the level of the old deck, with only the towers and their arches standing above it. The maintainer chose this on 20 November 2026, after playing the first build of the new look, and then chose to take every other obstacle out of the game as well, so the towers are the only cover and an invisible edge keeps the party on the line of the buried road. The towers' long shadows, baked into the snow, fall across the plain, and a tower fades to a ghost while it hides the party; its shadow stays. The maintainer chose the ghost and the baked shadows on 20 November 2026, after a full fade hid what stood in the way and took the towers' shadows with it. Thin ink poles with small rust flags stand every 25 m along both edges of the buried road, as on a polar route, so the way and the party's movement read on the white; they block nothing. Ice, with cracks, pressure ridges and rare channels of open water, can show where the wind has cleared the snow, and Brooklyn and Manhattan can show as half-buried blocks at the edges.

The bridge also uses the palette, the light and the camera's starting values, its world markers keep their size on screen, and its HUD is light and frosted, with the compass. A visual pass keeps the route, the collision layout, interaction anchors and the controls.

On 23 November 2026 the maintainer assigned the bridge environment in Blender before the robot. The [level source](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/levels/README.md#brooklyn-bridgeblend) now gives the towers faceted pointed arches and weathered bases, adds thin cable fans and places broad, low snow facets outside the walking route. The selected [gameplay concept](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/art/bridge/bridge-gameplay-v1.png) guides form and palette; its compressed composition does not replace the existing tower dimensions or spacing. The later camera B choice changes the framing while retaining that geometry. It gives more breathing room, but the towers' arches still crop up close. Both towers retain their independent ghost fade. The cables cast no runtime shadow and are omitted from the masonry's bounding-box shadow bake, which would otherwise turn thin strands into broad slabs. The subsequent robot blockout was rejected for its proportions. The maintainer subsequently selected C for a new Blender form study, retaining A for a possible later different-weapon variant. The maintainer accepted the resulting form and assigned Blender walking, turning and visual shooting studies with mirrored, reusable leg assemblies before bridge placement. The subsequent first-tower runtime integration is implemented and verified in Simulator; phone performance remains unverified.

## Rendering budget

Build decoration once, in the level's Blender file, with shared palette materials. A model in `blender/assets` keeps its own file. Decorative details do not need their own physics bodies.

- At most four explicit lights, with at most one casting shadows. Suns, point lights and spot lights count alike, and only a sun or a spot light can cast the shadow. Blender's export checks this for each level's lights. Under the daylight sun, a point or spot light shows only when it is very strong, in Blender's preview as in the game.
- At most 60,000 triangles and 150 draw calls in view, at most 16 materials, and a 400-triangle target for party characters. Today's shared-body pawns are under 300 triangles; [Miki's README](https://github.com/RonildoBraga/lauder/blob/0b596ad9a1cf46007bbfec9379f62a29fff637de/blender/assets/miki/README.md) records their provenance. Record the robot and complete scene's actual counts separately before making performance claims.
- No textures apart from baked ambient occlusion, at most 4 MB per level.
- No particles or postprocessing. A static paper-grain overlay and light snowfall are candidates, each to be measured on the phone and agreed first. Shots are the exception ([ADR 0007](decisions/0007-aiming-and-shot-feedback.md)): streaks, flashes, chips and marks made of plain blocks in the palette's colours, made once and reused.
- No line shows the leader's aim ([ADR 0008](decisions/0008-weapon-feel-and-combat-plan.md)). The pose shows it: the weapon held low across the body, or raised along the facing, and kicked by each shot; a sword's swing lifts its blade. Laura's blade glows in her colour and Tom's dome is see-through in his, so the [paired weapons](decisions/0021-paired-weapons.md) add no colour to the palette. Figures rock back from their own shots and away from a hit, and a downed hostile falls away from the shot. The figures have no rig, so these move whole figures and the weapon.
- No per-frame visual work beyond what gameplay needs, such as fading a landmark or sizing a marker.

These are limits, not measured performance guarantees. Record the actual scene, material and light counts and the validation with the change.

## Review and performance

Review the scene at the landscape phone aspect ratio in Simulator. The party, the walkable path, obstacles and useful landmarks should remain clear while moving, at the new camera distance as well.

The target is **60 fps on iPhone 13 Pro Max**. Simulator screenshots and successful checks do not establish device frame pacing, thermals or battery behaviour; report the verification gap explicitly.
