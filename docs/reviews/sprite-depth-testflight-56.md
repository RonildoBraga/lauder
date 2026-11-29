# Internal TestFlight 0.1.0 (56) — sprite depth and motion

**Updated:** 30 November 2026. **Status: available to the existing internal testers; all technical delivery gates complete.** Open **TestFlight → Lauder → Update**. Source integration/review, archive-bound checking, signing/core archive, symbols, single upload, Apple processing, exact notes and unchanged existing-tester access pass, including independent pre/post integrity audits of **127 / 145 assertions**. No physical installation or performance is claimed.

## Assignment and frozen source

The maintainer explicitly asked to check CI/Claude feedback, address outstanding findings, merge #305 and deliver through TestFlight ([assignment record](../history/prototype-plan-through-build-57.md#internal-testflight-build-56--preparation); project chat, no public permalink). The scope is internal TestFlight only, preserving user data, signing material and existing tester membership. New proposals are separate design work.

- **Version/build:** 0.1.0 (56), bundle `com.ronildo.lauder`.
- **Frozen main source:** `be89f42eee19699c4e5f0dab389237e1f0e97290`, [PR #305](https://github.com/RonildoBraga/lauder/pull/305).
- **Tree:** `aa843bb33b74a73a6786163f3b180765f5ef0843`, identical to reviewed `f164192`.
- **Review:** [Claude’s independent review](https://github.com/RonildoBraga/lauder/pull/305#issuecomment-7262379531) finds no code blocker and accepts capture-matched box depth. [Check307](https://github.com/RonildoBraga/lauder/actions/runs/46308329060) and GitGuardian pass on the reviewed source. His independent geometry/PNG analysis is distinct from Codex’s rendered tests; he did not run the app or full standard check.
- **Earlier delivery:** [build 55](sprite-phone-preview.md), source `2fb6d1a`, is the earlier delivered archive. #301 is integrated, and #302 is closed as incorporated with its delivery record preserved.

## Verified implementation and preview expectations

[The source-bound depth/motion report](sprite-depth-and-motion.md) retains the actual capture/check source `af2be21` and ordinary gameplay/default Release source `2721620`: 416 directional frames over six states; 750 paused captures / 150 fixtures; all ten ordinary sprite routes; default Release startup and resource/debug-exclusion checks. Those historical results are not relabelled as captures from this release commit. Build-56 local smoke/default Release checks also pass; the fresh integrated-source full check passes in **153.704 seconds native**, and the source-bound archive check separately passes in **152.516 seconds native** on frozen main `be89f42`.

The preview fixes flat-floor sprite burial using captured depth, and adds actual low-stick walking, held Guard and accepted-phase Dodge. The hero plus baked equipment use sprites; enemies and scenery remain 3D. Collision, stairs, contact and clocks retain their existing owners. Three shared atlas pages use **33,395,968 logical RGBA bytes / 31.85 MiB**, below the unchanged 32 MiB cap; logical bytes are not measured GPU residency.

When testing, try slow movement, running, stationary Guard, Dodge, Focus, all storeys, Pause/recovery and Retry. Expect the orange **Preview pose** label during unbaked states: Focus backpedal/strafe uses walk pictures; moving Guard uses a held pose; hit/stagger and death still use approximations. No terrain-aware feet or universal slope-contact fix is included. Colour remains uncalibrated against the live-lit world (#304); a darker hero is expected from the prior P2 comparison. Additional locomotion clips need a separate budget decision because only 158,464 logical bytes remain under the current cap.

## Verified delivery

| Gate | Current evidence |
| --- | --- |
| Lauder-specific discovery | Before archive, Lauder’s own app was identified and build 56 was verified unused across builds and accepted/processing reservations. Existing intended groups already distribute builds automatically; membership is preserved. |
| Frozen source and review | Main `be89f42`, identical reviewed tree; review and reviewed-source CI pass. |
| Archive-bound standard check | Pass on frozen main `be89f42`; 152.516 seconds native. |
| Signing, core archive and matching symbols | Verified. Independent preaudit: **127 assertions pass**, including canonical schema-2/416-frame/three-page payloads, source fingerprints, internal-only settings and no Debug entry points. |
| Single scoped upload | The one API-key-authenticated Xcode attempt returns exit 0 / command success at **08:11 AEDT on 30 November 2026** (receipt `2026-11-29T21:11:12.879145+00:00`). This alone does not establish Apple processing or tester access. |
| Apple processing and build state | Fresh readback at **08:13 AEDT on 30 November 2026** (`2026-11-29T21:13:29Z`) confirms COMPLETE processing, zero errors, VALID, unexpired, INTERNAL_ONLY / IN_BETA_TESTING. |
| Exact testing notes and existing-tester access | Existing intended groups contain build 56; intended internal testers have access, with group/tester sets unchanged. Exact **en-AU** notes and the actual build relationship are written/read back at **08:14 AEDT** (`2026-11-29T21:14:21Z`), including pose/colour/slope limits and unmeasured phone cost. |
| Final post-upload integrity audit | Independent **145-assertion postaudit passes** after the 127-assertion preaudit. Actual signed archive binary, matching dSYM, canonical resources and archive fingerprint are unchanged. |

The release command refreshes accepted/processing reservations before archive/upload and verifies source/check/archive fingerprints. Do not replay an attempted upload without checking its private attempt/status records. Private archives, credentials, full signing/API logs and receipts remain outside Git. Do not invite testers, uninstall data, change pricing/availability or submit a public App Store review.

Apple processing, notes/build relationship and existing-tester access are read back, and the final independent post-upload audit passes. Technical delivery is complete. Physical controls, readability, sustained frame pacing, mesh-loading cost and actual texture residency remain the separate [#280](https://github.com/RonildoBraga/lauder/issues/280)/[#281](https://github.com/RonildoBraga/lauder/issues/281) evaluation gates; they are not completed by upload or availability.
