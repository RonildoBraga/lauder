# Lauder architecture

This document owns software responsibilities. The [prototype plan](prototype-plan.md) owns active scope, verification and delivery; the [asset pipeline](sprite-asset-pipeline.md) owns content production. [ADR 0031](decisions/0031-blender-level-authoring.md) records the implemented Blender authoring migration in #329 on the unmerged scene-sprite candidate.

## Platform and boundaries

Use Swift 6, RealityKit, SwiftUI and Swift Testing, with one app/module and one hosted test target. Xcode 27.2 and iOS 27 or later are the baseline. Keep plain value rules separate from main-actor scene/UI owners. No third-party runtime dependency, custom ECS, generic combat framework or replacement game engine is needed.

| Owner | Responsibility | Boundary |
| --- | --- | --- |
| Saved Blender level + exporter | Authored spatial content, visual hierarchy, level/section tags and checked lighting/content resources | No runtime action, input or damage authority |
| Level loader / DungeonLayout | Decode/check generated data and expose typed geometry, connections, markers and render definitions | No independently maintained Swift copy of the authored level |
| Game / LauderApp / GameSession | Stable world lifetime, activity/idle timer, exploring/Pause/Resume/Restart modes | No duplicate spatial or combat state |
| GameControls / InputRules / TouchInput | Shared keyboard/controller/touch intents, capture generations, command priority and neutral gates | No action legality, stamina or damage |
| GameWorld | Scene subscription, fixed-step transaction, accepted input edges, loading and reset coordination | Delegates rules and presentation |
| DungeonRun | Mission, encounters, pickups, shortcut and retry progress over one simulation | No second hero or clock |
| DuelSimulation / DuelAction | Persistent opponents, accepted phases, facing/Focus, health/stamina, contact and outcomes | Plain values; no entities, UI or audio |
| DuelSpace / PartyMotion / Movement | Authored connection graph, swept circular collision and camera-relative movement | Content supplies dimensions; algorithms remain Swift |
| CameraRig / WorldCamera / CameraProjection | Fixed orientation, smooth framing/elevation and matching projections | Consumes Focus; never selects a target |
| MannequinLibrary / Mannequin | Checked body poses, matching 17-joint reference and fitted equipment | Consumes displacement/accepted phases; cannot schedule hits |
| DuelStage | Scene graph, actor appearance, equipment, warning and sound presentation | Consumes resolved state/events |
| SpriteAtlas / SpritePilot / SpriteDepthMesh | Checked appearance profiles, shared images/depth meshes and per-instance picture/heading/flash selection | No independent animation clock or image-derived collision |
| EnvironmentPresentation / EnvironmentSprites | Construct authored visual owners and bind captured appearance beneath them | Visual changes cannot alter collision or room eligibility |
| CandleLightingPilot (Debug) | Separate neutral-idle/native-room lighting diagnostic | No normal-play relighting, combat or navigation authority |
| RoomLightingComparison (Debug) | Source-derived static lighting and sprite/3D controls with an indirect atlas | No gameplay, production renderer or camera-cutaway authority |
| HouseLighting / HouseShadowBlockers (Normal native Release and explicit Debug comparison) | Source-derived native house lighting, per-actor floor receivers and independent physical shadow shell | No collision, gameplay, room eligibility or permanent sprite retirement |
| InteriorMembership / SectionCutaway / SealedSectionPresentation | Simulation-owned building/door eligibility; stable body-box reductions, opaque caps and grouped clipping | Conceal rooms outside without changing solid footprints |
| AttackWarningGeometry | Cached conservative ground cues from current reach, floors and scenery | No contact or damage authority |

The assigned [ADR 0034 comparison](decisions/0034-room-lighting-comparison.md) uses a separate saved room and checked triangle/UV/light export. A small PBR fixture combines baked indirect reflected radiance with live direct spotlights; matched static actor controls compare neutral images against actual pose boxes. Shell authoring uses a few controls to generate independently visible pieces. This does not change the production house schema or the current visibility rules. Keep camera cuts separate from physical light blockers and conceal interiors when outside. The [report](reviews/room-lighting-comparison.md) owns observed rendering limits.

The assigned [playable extension](decisions/0035-playable-house-lighting.md) links that approach to the unchanged house and existing animated rigs. `BakedIndirectTexture` shares only bounded HDR validation/upload. Receiver meshes remain below their original visibility owners; a fixed-camera shadow shell retains physical walls independently. The separate [lighting rig](../blender/lighting/house/README.md) links the canonical geometry and owns candle settings. Its source-bound output supplies appearance only, with each actor retaining its own floor/interior context.

The maintainer’s [ADR 0037 decision](decisions/0037-native-house-rendering.md) adopts that native core for normal Release, preserving the fixed camera, exposure, actor-floor updates and cutaways. Diagnostic defaults, telemetry, comparisons and capture/playtest runners stay Debug-only. Comparison textures and maps are excluded from the Release Bundle; source and Debug validation remain active.

## Swift conventions

Use Swift 6 language mode and complete concurrency checking. Session, UI and scene owners stay on the main actor; rules and geometry use plain Sendable values. Use Swift Testing and toolchain `swift format` with the committed `apple/.swift-format` (two-space indentation, 100-column lines). The standard check covers formatting, build and hosted tests.

## Content authority

The authoring direction is **saved Blender house → checked level export → typed Swift consumers**. The exported resource contains both the layout needed by gameplay and the visual/section graph needed by presentation. `DungeonLayout` remains a typed compatibility interface for existing consumers, not another editable set of level literals. Actors retain their separate saved rig/Actions and pose export. The [pipeline](sprite-asset-pipeline.md) describes files, coordinates, provenance and regeneration.

Blender owns where content is and how it is grouped. Swift owns how movement, collision, navigation, combat, input, progress and visibility behave. Exported markers carry data for known interactions; they do not embed scripts or action rules. Validate required IDs, references, transforms and complete coverage before building a playable scene. Missing or invalid current data must not silently select a previous hard-coded level.

[ADR 0036](decisions/0036-house-shell-authoring.md) applies connected-shell construction to the full house. Saved controls and shared references generate the structural boxes and their linked collision, doorway and cutaway markers through an explicit Blender update. Separate runtime sections, stable ownership and the level schema remain intact. Export validates freshness and reads the resulting saved geometry; it never rebuilds or saves the artist document. The first migration keeps footprint, storeys, exterior openings and stairs fixed, exposing only internal partition height and hall width. The [authoring guide](../blender/levels/house/README.md#update-the-connected-shell) owns that bounded editing workflow.

The migration preserves existing structure, IDs, ordering and labels, with only bounded numeric export differences recorded in the [plan](prototype-plan.md#verification-status). It introduces no second map, arbitrary mesh collider, navmesh or streamed world. New geometry support follows a demonstrated need and a separate bounded task. Earlier editable Swift literals remain historical migration evidence. For image production, a derived Simulator snapshot records the actual construction from exported data, including Swift Float32 transforms and generated caps. That bridge shares runtime geometry without duplicating its resolver in Python; it is not another authoring source.

[ADR 0032](decisions/0032-shared-sunset-lighting.md) defines shared sunset lighting. Saved SUN objects and exposure export through the world definition; capture and native-light consumers resolve that checked profile rather than owning separate lighting constants. The [pipeline](sprite-asset-pipeline.md#shared-lighting) owns calibration and baked-image limits. The preview script is editor tooling and has no runtime, export or save authority. Implementation/check status belongs in the plan.

[ADR 0033](decisions/0033-candle-lighting-pilot.md) covers the assigned #335 refinement: aligned cellar/ground/upper footprints and a bounded candle-lighting comparison. The saved house owns the common 20 × 9 metre interior footprint, aligned shell planes, room marker and POINT candle helpers. A separate checked pilot resource links those lights and the existing doorway; it does not introduce another authored layout or change world schema 2. The Blender **Exterior light control** inspects source lights globally and does not simulate runtime room filtering.

## Rules and presentation

`GameWorld` samples shared input, retains fresh edges until a fixed tick and advances one authoritative simulation at 120 Hz with bounded catch-up. Slow direct callers also subdivide contact intervals. Accepted attacks/dodges commit direction and spend stamina once; animation and pictures consume their phase/progress. The [input contract](prototype-plan.md#input-and-interaction-contract) owns mapping and priority.

Each actor carries its own floor/ramp context. Swept collision and the authored door/stair graph constrain walking, sprinting, dodges, lunges and pursuit. Floor holes stay solid except through valid stair traversal. Contact requires compatible surfaces, at most 0.8 m elevation separation and clear scenery. Guards preserve identity, health and owed action recovery while pursuing across rooms and levels. Room progress, package and medicine remain separate from actor presentation. Package and medicine use distinct exported position/area markers and explicit anchor levels; pickup requires the matching floor and no active stair traversal.

Each guard carries doorway exposure history; rendering, Focus and combat consume the same resolved value. Reveal uses the portal band, while concealment waits for deeper clearance. This prevents visual cutaways from authorising concealed attacks. Retry and Restart preserve their documented progression distinctions. The [walkthrough](gameplay-script.md) owns the player-facing route; the [return-path regression report](reviews/sentry-return-recovery.md) preserves the retained flat-control fixture's earlier fix.

Warnings preview the committed attack envelope, conservatively clipped to valid floors/scenery. They are cached by accepted action/origin/direction/topology, hidden on interruption or after wind-up, and never award damage. Sound consumes drained events once. Downloaded CC0 sounds chosen for later use sit unpackaged in the [sound library](../sounds/README.md), checked against its manifest. Held hidden mannequin references still fit grips; their measurements do not certify visible sprite contact or CPU savings.

## Rendering and asset ownership

The fixed orthographic camera uses 35° downward pitch, 45° yaw and approximately 14.998 m vertical span. CameraRig translates eye/target together toward the hero or focused pair and follows elevation. Debug perspective/pitch controls remain separate comparisons; captured images require the fixed capture camera.

The scene-sprite candidate uses two actor appearances and modular house images. Both sentries share one texture/mesh family while retaining separate heading, sample and flash state. Images project onto their capture's actual box surfaces with normal depth reads/writes, rather than a whole-building billboard. The [pipeline](sprite-asset-pipeline.md) owns exact clips, budgets, UV/pivot and alpha contracts; [ADR 0030](decisions/0030-scene-sprite-presentation.md) preserves the original capture allocation.

Visual parents retain authored storey/section ownership after image children attach. Outdoor house reductions select existing storey/base lines and add an opaque cap; indoor floors, partitions and props remain ineligible while outside. Entering shows the occupied room/floor and hides overhead content. Stable body boxes and restoration holds avoid pose-triggered flicker. Crossing groups use child clipping in their aligned parent frame. The low retained base/cap is an explicit readability trade-off. [ADR 0029](decisions/0029-sealed-section-cutaway-pilot.md) preserves the house/tall/passage evidence.

Native outdoor terrain, spatial cues and UI keep their own presentation. Baked images do not receive live relighting or dynamic cast shadows. Exported RGB/unlit intent retains the bounded capture shader; the checked world lighting profile supplies shared lighting intent rather than arbitrary source textures or shader nodes. Native 3D controls receive exported roughness/metallic values; image captures retain their fixed profile. Unsupported source material settings are rejected. Part captures exclude cross-part shadows/AO so hiding a roof cannot leave its shadow painted on the floor. The old workshop face atlas is a mutually exclusive Debug control. Scene preparation blocks input/simulation until every required family and binding validates, then requires neutral input; there is no silent mesh fallback.

The separate candle diagnostic draws neutral idle images on the existing depth surfaces/normals and uses source-derived native 3D room faces as its environment control. Per-actor light-layer ownership, candle falloff, doorway boundaries and camera cutaways are experiments, not normal gameplay features. The [original report](reviews/candle-lighting-pilot.md) retains the unsupported Simulator sun-exclusion failure and limited native-Mac observations. The [physical iPhone follow-up](reviews/candle-lighting-phone.md) establishes basic fixed-pose indoor sun exclusion and candle response on A15 hardware. Exterior/upper positive controls remain ineffective, so broader room/floor isolation is inconclusive. The maintainer did not accept the visual result and requested an approach review before further implementation. No moving gameplay, full animation/environment conversion or sustained phone performance is established.

## Lifecycle and verification

### Input and interruption

Pause freezes existing actors/action clocks and consumes suppressed input. Source/controller/activity changes cancel pending commands and require neutral release. Touch capture remains mounted through Pause, including centred-stick contacts. Retry resets rule state, poses and camera; one owned scene subscription is cancelled/replaced on reattachment. Foreground activity keeps the screen awake, Pause included; leaving restores normal locking.

Run the standard check and source-bound rendered routes described in [CONTRIBUTING](../CONTRIBUTING.md#validation). Loader/exporter contracts, actual Stage assembly, image payloads, independent instances, parent/clipping ownership and input/lifecycle tests verify different boundaries. The offline sampler must compile from its recipe's own source list; an app build alone does not cover that executable. Debug fixtures/faults/traces stay outside Release. Human readability, enjoyment and sustained iPhone memory/frame pacing require separate evidence.

The [decision index](decisions/README.md) and [history](history/README.md) preserve original assignments, alternatives, licensed assets and release reports. They do not authorise restoring the retired bridge/squad/shooting runtime.
