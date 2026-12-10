# Visual direction

Use full 3D models viewed through a fixed orthographic isometric camera, as selected in [ADR 0040](decisions/0040-full-3d-isometric.md). The nostalgic composition can come from silhouettes, colours, proportions and the camera; it no longer requires sprites. Blender remains the modelling and scene-authoring tool.

The first playable room uses simple shapes and distinct colours for hero, enemy, walls and floor. Priorities are a readable doorway, visible ground contact, stable silhouettes and correct overlap. Runtime lighting should make shape and facing readable without a debug view. The [asset pipeline](asset-pipeline.md) defines the current material subset, and the [plan](prototype-plan.md) owns verified results.

The maintainer liked the separate desert sanctuary study. Its monumental architecture, warm stone and small traveller offer a possible visual reference. That offline render is not a playable level, a measured real-time quality target or permission to expand this room's content. Further art production follows a concrete gameplay need and an assigned task.

Keep the scene small enough to inspect directly. Elaborate lighting, dynamic shadows, particles and finished character art are not prerequisites. A pleasing screenshot alone does not establish correct movement, occlusion or sustained performance.

Earlier frozen-world art, bridge palettes, house lighting and narrative characters remain authored historical material in [history](history/README.md). Their preservation does not make them current production requirements.
