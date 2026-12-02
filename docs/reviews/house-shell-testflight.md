# Connected-house TestFlight preview

The maintainer requested TestFlight delivery after [PR #341](https://github.com/RonildoBraga/lauder/pull/341). This authorises an internal preview before merge; the parent review gates remain open. This delivery does not adopt a permanent renderer or merge the stack.

## Source and configuration

The preview builds on `345078b`, preserving the connected house, aligned floors, both stairs and selective cutaways. Fresh Apple discovery selected unused **0.1.0 (60)** for Lauder's own bundle ID. Release uses `LAUDER_HOUSE_LIGHTING_PREVIEW` to open the native sunset/candle house previously tested by cable. It does not define `DEBUG`; scripted runners, static fixtures, capture controls and camera/input overrides remain excluded.

Only native lighting dependencies, registration/presentation hooks and exposure are enabled for the preview. The house shadow value is independent of the Debug-only room diagnostic. Existing source-loading failure and neutral-input gates remain intact. Debug fixture assertions stay in Debug so Release startup tests can compile without exposing diagnostic APIs.

## Validation

- Two hosted **Release** startup tests pass on an arm64 iPhone Simulator, with zero failures/skips. The new case sets conflicting sprite/static/light-disable defaults and verifies actual native lighting, exposure 2, no default image light, six floor candles, outdoor actor layers and an unpaused fixed-camera start. The existing failed-load case verifies that gameplay remains stopped.
- Normal no-argument Release launch is captured separately. Binary symbols exclude `PlaytestRunner`, `HouseLightingCapture`, `SpriteProbe`, `HouseTextureComparison` and `RoomLightingComparison`; the rendered app opens the ordinary outdoor start without a test HUD or static fixture.
- Genuine neutral 16-frame recapture, 21 room-reference actors refreshed from that atlas, and a new 512-sample room bake with black zero-bounce control. All six asset validators pass. All 12 PNG/HDR outputs remain byte-identical; static room geometry, UVs, lights, controls, camera and reference appearance are preserved. The canonical house remains `3d2be1697b1ee68b975317328ca4d18abb0ece049a204cb321e82f181c9acd6c`; texture allocation remains 117,414,144 / 117,440,512 bytes.
- The reproducible TestFlight command ran the full standard check against the exact reviewed clean preview commit. It then verified the signed archive, bundle/version/build/team and matching symbols before API-authenticated upload.

## Verified delivery — 2 December 2026

| Receipt | Value |
| --- | --- |
| Version/build | **0.1.0 (60)** |
| Archived source | `4444ec09e4a96643a4231aa8e2de08268b1ffe2d` |
| Reviewed tree | `20fe5678ab322789a1a9654fa0f43e26596fda13` |
| Archive fingerprint | `574915fbed939fdd0a789c4542b5eb19be485e406a3f3c90e478627fe4b00601` |
| Full standard check | Passed, receipt bound to the frozen source |
| Signature / dSYM / bundle / team | Verified |
| Apple upload / processing | `COMPLETE` / `VALID`, no upload errors |
| Internal build state / audience | `IN_BETA_TESTING` / `INTERNAL_ONLY`, unexpired |
| Existing tester access | Build present in all original internal groups; group and tester sets unchanged |
| Test notes | English (Australia), written and read back |

Independent Codex review found no blocker in the exact source/tree before archive. Xcode archive/export used the existing API-key authentication and the Lauder-only internal distribution settings. The source, check receipt and archive fingerprint were reverified before upload. Private API receipts, full logs, signed archive and matching symbols are retained outside Git. [PR #342](https://github.com/RonildoBraga/lauder/pull/342) records delivery; subsequent documentation commits do not change the binary's source above.

No merge, tester invitation, app uninstall or public App Store submission occurred. Availability in TestFlight is distinct from installation, physical controls, appearance acceptance or sustained device performance. Claude review remains requested before merging.
