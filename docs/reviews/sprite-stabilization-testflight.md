# Sprite stabilization TestFlight delivery

**Codex — release implementer.** The maintainer approved stabilization, bounded Simulator shadow controls and TestFlight delivery with “proceed” (project chat, 3 December 2026). **0.1.0 (61)** is processed and available to the existing internal testers. Installation and physical acceptance remain unverified.

## Source and changes

[PR #358](https://github.com/RonildoBraga/lauder/pull/358) merged as `415ded540628d20e0a17a0b167e9c9d03bfdae99`, preserving the exact reviewed tree of `30d15a4fa1373ac0e4e62979a8a8675cef3a7e27`. It addresses [#357](https://github.com/RonildoBraga/lauder/issues/357): stale world content now rejects a house capture before Blender/output creation, and documentation distinguishes authored section colour through the lit transform from literal unlit colour. No palette acceptance is inferred.

Strict producer fingerprints remain enforced. Genuine current-source export and all 131 house captures reproduce all 13 production PNGs, frame/instance/page records, world/field data and canonical Blender sources. Only the house manifest's validator fingerprint changes. Gameplay, inputs, aligned floors/stairs, sealed cutaways and animation coverage remain unchanged.

This is a normal clean-`main` release, not a pre-merge preview. Apple discovery confirmed build 61 unused. Its new authorization is distinct from the earlier cancelled build-61 attempt; [native build 60](house-shell-testflight.md) remains historical evidence.

## Verified delivery — 3 December 2026

| Receipt | Value |
| --- | --- |
| Version/build | **0.1.0 (61)** |
| Archived source | `415ded540628d20e0a17a0b167e9c9d03bfdae99` |
| Reviewed/source tree | `7ce3d53e355e79ab39cfc64f78978e5e074c38f3` |
| Archive fingerprint | `60e23f0c18c8526e41e78ec4fe4cddf81df72feae95ae3fcd9ab9d7329f5e3ac` |
| Exact reviewed-source local checks | 383 Debug and five optimized Release tests passed, no failures/skips |
| Archive standard check | Passed on the archived source; completed Debug result records 383 passed, zero failed/skipped; optimized Release startup/resource result records five passed, no failures/skips |
| CI | [Run #391](https://github.com/RonildoBraga/lauder/actions/runs/47001047128) passed on the exact reviewed tree, 24m 51s |
| Signature / dSYM / bundle / team | Verified; matching binary/symbol UUIDs |
| Canonical archive resources | 19 files match source bytes, including all 13 PNG pages; retired resource list absent |
| Apple upload / processing | `COMPLETE` / `VALID`, zero upload errors |
| Internal build state / audience | `IN_BETA_TESTING` / `INTERNAL_ONLY`, unexpired |
| Existing tester access | All original internal groups contain the build; group/tester sets unchanged |
| Test notes | English (Australia), written and read back against the verified build |

The API-authenticated workflow uses Lauder's own App Store Connect record and internal distribution settings. Independent read-only audit rehashed the actual archive and canonical resources before upload. Private API receipts, logs, signed archive, matching symbols and source-bound evidence remain outside Git. No app uninstall, tester invitation, pricing/public-availability change or public App Store submission occurred.

## Limits and next playtest

Hero, sentries and house use baked sprites: sunset outside and candlelight inside. Static shadows are baked; moving actors do not yet cast dynamic shadows. The [bounded material study](sprite-only-migration.md#bounded-material-follow-up) establishes experimental controls, not an adopted production receiver or measured phone cost. [#355](https://github.com/RonildoBraga/lauder/issues/355) retains production-shadow and sustained-performance work.

The earlier [phone trace](sprite-phone-validation.md) measures source `837eb1b`, not this delivery. Its short smooth Fair-state result establishes neither a Nominal baseline nor sustained thermal efficiency. TestFlight availability does not establish installation or appearance acceptance.

Inspect stone tops/doorway edges and exterior concealment, traverse both stairs, and try Focus/Guard/Dodge/Run. [#343](https://github.com/RonildoBraga/lauder/issues/343) retains human feedback on whether the upstairs medical reserve creates a meaningful recovery choice before the cellar return. Longer-session responsiveness and warmth remain feedback/profiling work. Unrelated [#330](https://github.com/RonildoBraga/lauder/issues/330) audio proposals are not adopted or closed by this delivery.
