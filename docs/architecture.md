# Lauder architecture

This document owns runtime responsibilities. The [asset pipeline](sprite-asset-pipeline.md) owns production, the [prototype plan](prototype-plan.md) owns scope and verification, and [ADR 0038](decisions/0038-sprite-only-presentation.md) records the sprite-only direction.

## Platform and boundaries

Use Swift 6, RealityKit, SwiftUI and Swift Testing with one app/module and one hosted test target. Xcode 27.2 and iOS 27 or later are the baseline. Keep value rules separate from main-actor presentation. No third-party runtime dependency, custom ECS or generic renderer framework is needed.

| Owner | Responsibility | Boundary |
| --- | --- | --- |
| Saved Blender house, lighting and animation sources | Editable geometry, floor/section ownership, lighting and rig/Actions | No gameplay or input authority |
| Export/bake tools | Checked level/pose data, images, light field and provenance | No second editable world |
| Level loader / DungeonLayout | Typed geometry, connections, markers and visibility definitions | No independently maintained Swift layout |
| LauderApp / GameSession | Stable world lifetime, activity, idle timer and play/Pause modes | No duplicate combat/spatial state |
| GameControls / InputRules / TouchInput | Shared keyboard/controller/touch intents and release gates | No action legality, stamina or damage |
| DuelSimulation / DungeonRun | Combat, pursuit, movement constraints and mission state | No RealityKit or SwiftUI dependency |
| GameWorld | Scene subscription, fixed-step transaction, loading and reset | Delegate rules, input and presentation |
| DuelStage / environment presentation | Bind current rule state to scene owners and feedback | Never award hits or infer collision from pixels |
| Sprite resources / depth meshes | Shared images, captured geometry and per-instance pose/heading/flash | No movement or animation timing authority |
| Baked light-field sampler | Approximate actor tint from authored lighting and existing membership | No live candle renderer or new room graph |

## Swift conventions

Use Swift 6 language mode and the selected toolchain's `swift format` with `apple/.swift-format`. Use Swift Testing. Mark scene/UI owners `@MainActor`; plain rules remain deterministic value types. Prefer concrete small types and existing helpers over speculative protocols, packages or frameworks. Keep runtime resources validated and fallible at load boundaries.

## Rules and presentation

Input is sampled once into the shared rules. Accepted commands and the fixed-step simulation determine action timing, movement, stamina, contacts and progression. Presentation consumes the resulting state/events; rendered pixels, warnings and animation frames cannot award damage. Both sentries share resources while retaining independent state. Attack warnings are clipped to valid floors/scenery and cached; sound consumes drained events once. Accepted enemy preparations emit their profile-specific cue once, before the swing. A small immediate audio consumer retains a bounded voice per cue, mixes with other audio and drops interrupted sounds rather than queuing or replaying them.

The saved house supplies one ground floor, connected rooms, a roof and section metadata. The reusable level schema can describe ramps and additional floors, but the playable source has neither; navigation indexes only authored floors. Runtime movement, navigation, interior membership and camera-cutaway algorithms consume that checked data. Keep floors and routes freely traversable; danger comes from pursuing enemies, not artificial combat gates. The [walkthrough](gameplay-script.md) owns the playable route.

## House authoring and delivery

[ADR 0040](decisions/0040-connected-exterior-wall-mesh.md) assigns one connected hollow exterior-wall mesh with real door/window apertures as the editable authority. Roof, floor and interior partitions remain separate. This corrects the earlier numeric-control assembly; implementation and verification status belong to the [plan](prototype-plan.md#connected-exterior-wall-authoring--in-progress).

An explicit **Update house shell** derives an exact-box delivery cache from the evaluated source mesh for the existing level exporter, sprite capture and cutaway owners. The cache is generated, hidden and selection-locked; it is not another editable layout. Export rejects stale geometry, unsupported topology/material assignments and source/cache disagreement instead of silently repairing or approximating them. Stable runtime roles and material ownership remain validated. No arbitrary-mesh physics or new runtime schema is introduced.

Blender displays the connected source while the cache collection is hidden from viewport/render. Cache objects retain their individual enablement flags for export; bake tools copy the validated delivery geometry into a disposable scene. The source mesh has a separate authoring role and no sprite identity, so it cannot become a second exported visual or shadow caster. Camera-only window seals conceal interiors when viewed outside; they are presentation helpers and never fill the physical apertures used for lighting. Ground-level collision still prevents actors passing through window sills.

## Rendering and asset ownership

Hero, sentries and house use pre-rendered images on capture-matched depth surfaces. Movement and body facing remain continuous; image selection uses eight headings and sampled poses. The orthographic camera stays at 35° downward pitch and 45° yaw. Images require that fixed capture basis and cannot support arbitrary camera orbit.

Shared resources cache atlas pages and depth meshes once per appearance. Per-instance presenters select frames, transforms and hit feedback. Authored visual parents retain storey/section ownership when image children replace their appearance. Images are never collision geometry. The [pipeline](sprite-asset-pipeline.md) owns exact image, phase, pivot, alpha, packing and provenance contracts.

World-space bakes preserve sunset outdoors and candlelight indoors. A small per-floor light field supplies approximate actor colour; it does not physically relight baked pixels. Ordinary terrain and gameplay cues retain simple 3D geometry and shadowless outdoor lighting. There is one normal sprite presentation, with no native-house fallback or permanent comparison-mode matrix.

Visibility remains independent of illumination. Exterior cutaways retain opaque bases/caps and conceal room content; entering shows the occupied room/floor while hiding overhead content. Stable body bounds and restoration holds prevent pose-triggered flicker. Camera-hidden static walls can still block light during the bake. Movable doors/gates and actors must not be painted into other owners' images.

Unlit images do not automatically receive dynamic light shadows. Near-contact controls show a lit-receiver shadow and an unlit-receiver negative in Simulator and on the baseline iPhone; they do not establish production sprite reception. A bounded emissive-receiver/unlit-caster study also finds no compatible production method. The [phone report](reviews/sprite-phone-validation.md) and [follow-up](reviews/sprite-only-migration.md#near-contact-shadow-follow-up) retain the actual scope. Do not reintroduce the native house renderer to hide that limitation.

## Lifecycle and verification

### Input and interruption

Pause freezes action clocks and consumes suppressed input. Source/controller/activity changes cancel captures and commands, then require neutral release. Touch capture stays mounted through Pause, including centred-stick contacts. Retry resets rule state, poses and camera. One owned scene subscription is replaced/cancelled on reattachment. Foreground play and Pause keep the screen awake; leaving restores normal locking.

Run the [standard check](../CONTRIBUTING.md#validation), actual optimized Release startup/resource tests and rendered routes. Validate production source/export/bake receipts, actual loaded PNG/depth buffers, independent instances, clipping and lifecycle at their own boundaries. Debug capture/trace tools stay out of Release; missing or stale production resources block play clearly.

Logical atlas bytes are not GPU residency or battery cost. Record actual physical-device appearance, affected controls, sustained frame/GPU timing, memory and thermal conditions before claiming support or efficiency. The maintainer removed native retention as a cleanup gate; this does not turn unmeasured sprite performance into a pass.

Downloaded CC0/CC BY sounds chosen for later audition sit unpackaged in the [sound library](../sounds/README.md), checked against its manifest. [History](history/README.md) preserves retired experiments and source-bound delivery evidence; it is not current implementation guidance.
