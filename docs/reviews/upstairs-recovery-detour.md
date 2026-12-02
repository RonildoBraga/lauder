# Upstairs recovery detour

Tracking: [#343](https://github.com/RonildoBraga/lauder/issues/343). This is a small exploration experiment on the build-60 house, separate from the [doorway timing investigation](https://github.com/RonildoBraga/lauder/pull/344).

## Behaviour and ownership

The mission package remains in the cellar. The existing medical reserve moves upstairs, giving an injured player a choice between a recovery detour and the direct objective route. It still restores at most 40 health once per life, is preserved at full health and resets on Retry. Only the opened service shortcut survives Retry; Restart resets the route. Both guards, all paths, controls, camera, lighting, collisions and stairs retain their existing rules.

The saved Blender house supplies separate medicine and package position/area markers and explicit floor links. Swift checks the occupied floor and rejects pickup during stair traversal. Existing visual owners retain floor visibility; no new inventory or interaction framework is introduced. The walkthrough and ordinary input-driven scenarios cover both choices.

## Source and asset proof

| Artifact | SHA-256 |
| --- | --- |
| Saved house | `ef94c6342704f8f9158ba66d3205603166cf95891653e4058f28ff3ffcc4170c` |
| Runtime world | `9499f3fc584441d4c52bcaf25d1fd3a085674ed1b32bc125ff41873baf7ffc8a` |

Saved/reloaded migration proof changes only eight existing medical objects and adds two package markers. All 136 managed structural pieces, package appearance, lights and unrelated objects are unchanged. Twelve portable level tests, 55 source/exporter controls, 20 shell controls and cold-session UI validation pass against scratch copies.

Strict source bindings require genuine refreshed captures: 416 hero frames, 736 sentry frames, 58 house archetypes from 131 actual runtime instances, 16 neutral poses, 156 workshop faces, and both 512-sample indirect bakes. All six asset validators pass. All 12 canonical PNG/HDR payloads remain byte-identical; only their matching source/reference receipts change. The separate room reference rebuild preserves its static geometry, UVs, appearance, lighting and controls. Combined declared allocation stays **117,414,144 / 117,440,512 bytes**; this is not measured GPU residency.

Medical top/side faces classify as upper; floor-touching undersides retain the existing spatial sampler's ground classification. The cellar package has the analogous cellar/outside underside split. Both remain nonphysical, non-indirect props beneath their correct visual owners; no lighting classifier was changed.

## Verification and review

The full `./scripts/check` passes, including formatting, source/asset/privacy/release contracts, the Xcode build and hosted Swift Testing (213.972 s native-test interval). Five native house-lighting routes pass **31/31 steps / 16,716 lighting-validated frames**: recovery detour, direct journey, death/Retry shortcut, upstairs pursuit and two-guard cellar pressure. The direct journey escapes with 60 health and unused medicine; the recovery detour finishes at 100 health after using the upstairs reserve and bypassing the second fight. The retained sprite recovery route also passes **7/7 steps / 4,200 frames**, checking actual hero/sentry/house image resources and depth bindings. Across both rendering paths, six routes pass **38/38 steps / 20,916 frames**. Sprite grip measurements remain hidden-reference checks, not proof of image-hand alignment. Regression coverage includes real combat injury, independent pickups, full-health reserve preservation, wrong-floor rejection, one-use recovery, marker visibility and Retry/Restart. Direct, recovery-detour and shortcut scenarios use ordinary shared input without injected health, position or progress.

The live Blender session displays this saved source through MCP, with floor presets and shell controls. Its earlier unsaved artist scene was independently preserved before loading; no display step saved over it. Solid viewport inspection establishes geometry, not final sunset/candle rendering.

Claude review is requested on [PR #349](https://github.com/RonildoBraga/lauder/pull/349) before merge. Claude independently confirmed and closed #323’s timing report. Parent-stack findings [#345–348](https://github.com/RonildoBraga/lauder/issues/345) remain separate pre-merge work, tracked individually in the [plan](../prototype-plan.md#next-gate); this pickup relocation does not resolve them. TestFlight 60 remains the delivered build; this change is not uploaded. Simulator evidence does not establish phone performance, control comfort or whether the new route choice is enjoyable.
