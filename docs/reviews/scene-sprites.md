# Scene-sprite candidate verification

Codex — implementer. Candidate for [#327](https://github.com/RonildoBraga/lauder/issues/327), checked on 1 December 2026 with Xcode 27.2 and an iPhone 17 Simulator. This is source/Simulator evidence, not phone acceptance or a new TestFlight delivery.

**Historical source:** `ad03605`. Counts and commands below describe that capture. [The Blender migration report](blender-world-authoring.md) records current inputs and results. In #331, `--sprite-pilot` alone selects the full scene; adding `--house-textures` explicitly selects the separate legacy workshop control.

## Actual coverage

Hero and equipment use the unchanged 416-frame appearance. Both sentries use the separate orange, long-sword/no-shield appearance: 736 frames covering idle, walk/run, backward/strafe, sweep, thrust and hit. The house uses 74 pre-rendered primitive archetypes serving 133 independently visible instances, including floors, stairs, caps, doors and retained fixtures. Images use ordinary capture-matched 3D depth surfaces; existing rules still own collision, elevation, membership and combat.

Terrain/perimeters, spatial warnings, Focus, cleared/exit indicators and interface graphics retain native presentation. House captures use the original greybox material colours; the previous workshop-pattern atlas remains a separate Debug control. This is a rendering conversion, not new artwork. Baked image lighting does not provide dynamic relighting or cast shadows.

## Source and payload gates

- Full `./scripts/check`: **PASS**, including formatting, build, hosted Swift Testing, 29 source/packaging contract tests, 50 actor/house validation tests and 26 card/probe tests. Native tests compare every sentry capture with the actual independent Stage assembly; deliberate proxy/blade and stale-render-binding mutations fail.
- Hero refresh: all three encoded PNG pages/hashes, frame data, clip data and assembly match the previous capture exactly. New producer provenance comes from genuine headless captures; saved Blender sources remain unchanged.
- Packed logical RGBA: hero 33,482,368 bytes; one shared sentry family 61,442,048; house 16,678,912. Total **111,603,328 bytes / 106.433 MiB**, below the 112 MiB scene ceiling. This excludes CPU copies, mesh memory and other engine allocations; GPU allocation/residency is unmeasured.
- The original 48 MiB sentry estimate failed. Full-scale crops alone require 56.730 MiB; packing uses 58.596 MiB with 3.184% overhead. Its family ceiling is 64 MiB without raising the aggregate limit. The house misses its aspirational 8 MiB target while remaining below its explicit 32 MiB bound.
- All 74 packed house frames contain pixels surviving the runtime `.5` alpha threshold; the smallest visible population is 15 pixels.
- Release Simulator build and independent Bundle audit: **PASS**. All three manifests and eight PNG pages preserve their validated bytes with unique basenames. Normal Release startup is checked separately below.

## Rendered ordinary gameplay

```sh
./apple/scripts/playtest outdoor-journey outdoor-pursuit outdoor-retreat \
  outdoor-pressure outdoor-wall-contact outdoor-cutaway \
  --sprite-pilot --house-textures
```

All six routes pass: **40 steps / 11,694 rendered frames**. Every frame passes the scene gate: exact authoritative visible guard IDs, current fighter/pose inputs, actual frame/phase/mesh/page/material/UV binding, one shared sentry resource family and 133 house bindings. The separate hero trace verifies actual loaded page hashes, dimensions and depth meshes. Guard binding proof comes from the live gate, not from relabelling the hero-only trace.

| Route | Steps | Frames | Simulated seconds |
| --- | ---: | ---: | ---: |
| `outdoor-cutaway` | 6/6 | 1,763 | 29.6 |
| `outdoor-journey` | 8/8 | 5,327 | 91.7 |
| `outdoor-pressure` | 4/4 | 1,402 | 24.2 |
| `outdoor-pursuit` | 4/4 | 1,284 | 21.7 |
| `outdoor-retreat` | 4/4 | 661 | 11.3 |
| `outdoor-wall-contact` | 14/14 | 1,257 | 21.1 |

These cover both stair directions, guards following across levels, two-enemy pressure and Retry, real held-input exterior wall contact, concealed rooms and stable exterior cutaways. Timing is from Simulator and does not establish sustained iPhone performance.

![Captured hero and sentry sprites during a thrust wind-up](scene-sprites/combat.jpg)

![The same sentry pursues upstairs with sprites active](scene-sprites/stairs.jpg)

![Exterior cutaway reveals outdoor footing while concealing the house interior](scene-sprites/sealed-cutaway.jpg)

## Static and Release checks

Ten actual sprite captures pass: workshop, entrance, stairs, upper floor, cellar, east/west exteriors, east/west contact and retained east-door exposure. Every capture reports 133 sprite bindings, a zero rule clock and no section-validation errors. Doorway threats report enabled sentry images with matching requested/bound frames. Exterior/contact views conceal interiors; the west cutaway retains the 0.28 m sealed cap. Independent visual review of the west exterior and east contact found no obvious registration, double-render or clipping defect.

Normal Release was installed and launched in Simulator without any Debug arguments. After resource preparation, the world and hero appeared with “Sprite characters · sprite house · 3D terrain”; no unavailable-asset banner remained. The loading frame was preserved separately rather than treated as a ready-world screenshot. Cold-start duration and sustained phone performance remain unmeasured.

## Remaining gates

Claude review, any merge and a new phone/TestFlight delivery remain separate gates. TestFlight 0.1.0 (59), source `b6afe34`, is unchanged.
