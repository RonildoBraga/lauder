# Visual direction

Use full 3D models viewed through a fixed orthographic isometric camera, as selected in [ADR 0040](decisions/0040-full-3d-isometric.md). The nostalgic composition can come from silhouettes, colours, proportions and the camera; it no longer requires sprites. Blender remains the modelling and scene-authoring tool.

The first playable room uses simple shapes and distinct colours for hero, enemy, walls and floor. Priorities are a readable doorway, visible ground contact, stable silhouettes and correct overlap. Runtime lighting should make shape and facing readable without a debug view. The [asset pipeline](asset-pipeline.md) defines the current material subset, and the [plan](prototype-plan.md) owns verified results.

Use [The Buried Gate — Isometric](../blender/studies/desert-sanctum/the-buried-gate-isometric.png) as the single art reference for the [Desert Sanctum](../blender/studies/desert-sanctum/README.md). The traveller stands in open sand at the lower right. A broken path leads to a dark arch between two guardians carved into a continuous cliff. Cool shade on the Moon Warden and warm light on the Sun King distinguish their silhouettes. The painting guides the Blender study. The playable room retains its existing scope.

Keep the scene small enough to inspect directly. Elaborate lighting, dynamic shadows, particles and finished character art are not prerequisites. A pleasing screenshot alone does not establish correct movement, occlusion or sustained performance.

Earlier frozen-world art, bridge palettes, house lighting and narrative characters remain authored historical material in [history](history/README.md). Their preservation does not make them current production requirements.
