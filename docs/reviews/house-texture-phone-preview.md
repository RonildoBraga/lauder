# House-texture internal phone preview

**Date:** 30 November 2026. **Agent:** Codex, release coordinator. **Intended version/build:** 0.1.0 (57). **Tracking:** [#306](https://github.com/RonildoBraga/lauder/issues/306), based on [#308](https://github.com/RonildoBraga/lauder/pull/308) source `6931b7d`.

## Assignment and retained control

After the one-room Simulator pilot, the maintainer says **“deploy to my phone”** (project chat; no public permalink). The established delivery channel is internal TestFlight. This explicitly assigns a reviewed named-branch preview before merge, preserving main and #308 as controls. It does not authorize a merge, wider environment conversion, tester invitations, uninstall, public App Store review or distribution/pricing changes. No connected iPhone or Apple password is required for normal API-key upload.

## Release behaviour

The earlier pilot is Debug-only: uploading its unchanged Release configuration would omit the baked workshop. This preview compiles the same checked texture loader and box tracking into Release. Startup awaits the hero and workshop assets inside the existing input-blocking transaction; resource/layout/hash/load failure blocks gameplay and displays asset guidance. Successful preparation requires neutral input. The existing environment's shared loading task remains idempotent across repeated/concurrent calls.

The HUD identifies **“baked workshop”** only after that environment successfully binds its surfaces. This is a visible check of real default Release activation, not a label derived from a launch flag. Debug retains the original opt-in/control. Static comparison fixtures, geometry export, scripted input, trace/fault/probe controls and camera overrides stay excluded from Release.

No gameplay/collision/navigation/animation source or hero/house resource bytes change. The same 26 box pieces, 156 charts and 1020×924 page retain their original exterior-plane subdivisions, material partitions, cutaway groups and 3,769,920-byte logical RGBA budget. The continuous shell exterior/caps remain live-lit. [The original comparison report](house-texture-pilot/README.md) owns its static images and bounded colour/performance limits; its old Release-exclusion audit applies to that Debug-only checkpoint, not this preview.

## Required delivery evidence

- Completed review of the prepared source, exact-source CI and the complete standard check; preserve concrete findings and their resolutions on GitHub. A review request is not a completed Claude review.
- Actual **no-argument Release Simulator startup**, build label and successful baked-workshop binding; Debug-only export/comparison/probe/fault flags absent. Verify canonical resources byte for byte and retain ordinary candidate-route coverage separately from startup.
- Fresh Lauder-specific build reservation and unchanged existing tester/group discovery; commit the intended unused number before source freeze.
- Archive-bound check receipt on a clean named preview branch, exact reviewed tree, correct bundle/version/build/team/signature, matching dSYM and stable archive fingerprint. Preserve source/branch/archive/evidence throughout upload and verification.
- One upload attempt using API authentication and fixed internal-only Lauder export settings. Inspect status after any interruption rather than replay an attempted upload.
- Successful Apple processing, valid/unexpired internal beta state and confirmed access for the original testers; exact en-AU notes written/read back against the new build.
- Independent post-upload source/archive/check/resource integrity audit. Upload-command success alone is not delivery.

Current receipts are posted in [#306](https://github.com/RonildoBraga/lauder/issues/306) and its linked preview PR, so the source can remain frozen throughout processing and later status checks. Private keys, JWTs, signing/team details, app/tester/device identifiers, full logs and archives stay outside Git under `.local/`.

Availability is not physical installation or acceptance. Colour matching, terrain-aware sprite feet, unsupported pose composition, actual GPU residency and sustained phone performance retain their existing limitations and separate #304/#280/#281 gates. TestFlight build 56 remains the earlier sprite/depth comparison; this preview adds only the bounded baked workshop.
