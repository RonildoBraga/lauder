# Legacy cleanup review

**Date:** 29 November 2026. **Agent:** Codex, implementation auditor. **Status:** the maintainer-approved 67-file asset inventory and its 19 bridge-only tool paths are removed and incorporated into main through [integration #291](https://github.com/RonildoBraga/lauder/pull/291). Isolated export/rebuild provenance verification, complete native checks and exact-source CI pass. Original source heads/history remain preserved; earlier PR #290 is closed as incorporated, not individually squash-merged.

## Active code and resources

The active outdoor/house prototype has one hero and melee combat. Its application sources contain no bridge, squad, firearms, projectile, robot or companion implementation. There are no third-party runtime packages. The runtime asset contract lists only `apple/sources/content/mannequin.json` and the three WAV files in `apple/sources/content/sounds`; the app icon has its own asset catalogue. No historical USDZ, concept image, Blender source or preview movie is packaged.

The preceding source cleanup removed only verified unused declarations: the HUD's `muted` and `warning` colours, the unused `GameControls.activeController` adapter, `DuelStage.environmentLevelName` and its backing `EnvironmentPresentation.levelName` getter, and `DungeonLayout.cellarDiscovery`, whose position is already supplied by `healingPosition`. A source-reference search found no consumers. Native validation is recorded with the addressing PR, not inferred from this inventory.

`PartyMotion` remains the shared continuous swept-circle collision implementation. Its name comes from the previous prototype; it is not companion AI. `apple/tests/support/TestYard.swift` and older far-coordinate collision/projection tests preserve meaningful numeric regressions. The three current sound samples remain useful swing/body/block feedback even though they originated in the bridge prototype.

## Approved authored-material removal

[AGENTS.md](../AGENTS.md#destructive-changes) requires specific-item approval before deleting valuable authored data. **Maintainer decision, relayed in this task:** remove the exact 67-file inventory below and retire its bridge-only editor/export tooling (project chat; no public permalink). This specific approval supersedes [ADR 0022](decisions/0022-single-hero-graybox-duel.md) and [ADR 0023](decisions/0023-basic-rig-dungeon-prototype.md) only where they retained these files in the current tree. Their historical decisions and measurements remain intact. The four directory sets below have been removed from this worktree; history, checkpoints and the active mannequin pipeline remain.

| Directory set | Tracked files | Hydrated payload bytes | Material |
| --- | ---: | ---: | --- |
| `art/` | 16 | 10,256,479 | Bridge/robot/party concepts, generation prompts and attribution |
| `blender/assets/` | 23 | 4,939,630 | Historical character/enemy Blender sources, motion previews and credits |
| `blender/levels/` | 2 | 136,766 | Historical bridge level source and authoring description |
| `blender/reference-exports/` | 26 | 771,230 | Bridge layout/content references, seven model exports and thirteen retired sounds |
| **Total** | **67** | **16,104,105** | Approximately **15.36 MiB** |

This inventory uses the 67 tracked paths in source checkpoint `0b596ad9a1cf46007bbfec9379f62a29fff637de` and their hydrated payload sizes. All listed LFS files were downloaded payloads when inspected. It excludes ignored `.local` data, generated builds, other worktrees and Git history. Git object sizes alone would undercount LFS payloads. Removing current files does not reclaim their historical LFS storage automatically. Recover the exact sources, provenance and tooling from [immutable checkpoint 0b596ad](https://github.com/RonildoBraga/lauder/tree/0b596ad9a1cf46007bbfec9379f62a29fff637de), using that revision's instructions and required LFS payloads in a separate worktree.

### Provenance and dependent tools

These are authored studies, not disposable build caches. Their local README, prompt and credit files belong with their assets. In particular, the reference-derived spider concepts, robot models, motion and renders retain file-level CC BY 4.0 notices naming rznn7 and the original reference; the repository's MIT licence does not override those notices. The heavy-walker USDZ embeds its canonical credit and has a separate acknowledgement export. Do not retain or redistribute those assets while deleting their provenance.

The retired bridge model/level registrations, source/output fingerprints, extension tests and four export/intake wrappers are historical-only dependencies. Their checks and resource-contract requirements are retired with the assets, rather than leaving the standard check dependent on missing files. Current resource, input, collision, mannequin and release checks remain.

The separately approved historical exporter/tooling set contains 19 tracked files and 203,982 bytes, listed below. Its former `blender/scripts/` wrappers are removed; that folder now holds only the current source-privacy helper and its tests. Historical Markdown asset links point to the verified immutable checkpoint instead of dangling paths.

The mannequin builder's shared privacy dependency is extracted to `blender/scripts/privacy.py` before retiring the extension. Its two functions preserve the old function bodies; standalone tests exercise stale fixed-buffer bytes, file-browser paths, relative libraries/images and append history. The existing build/export entry points remain. The exporter and verifier now bind the exact three tool/dependency fingerprints, including the helper; a negative control confirms missing helper coverage fails.

Headless Blender 5.3.0 was run in two isolated copies: export the unchanged saved Actions, and rebuild the complete recipe from the immutable original. Both produce byte-identical runtime JSON. Protected `original-party.blend`, `mannequin.blend` and runtime JSON hashes stay unchanged. Only the actual saved-Action export's new tool/dependency receipt is adopted; no fingerprint is changed merely to suppress a failure. The open Blender scene is untouched. Private logs, hashes and receipts are preserved outside Git; generated scratch copies are disposable.

The complete `./scripts/check` passes, including the 13 retained active-contract mutation tests, mannequin dependency/payload verification, release/recording checks, two privacy tests, generated assets, formatting, native build and hosted Swift Testing (**80.088 seconds** native testing). All **585** relative Markdown file links in the remaining tree resolve; 25 links to removed historical material point at verified checkpoint objects. Independent Codex cross-review confirms exact approved deletions, unchanged protected hashes and active guards. Application sources, tests and runtime resources are byte-identical to #289, whose 14 rendered continuous/held routes and strict grip diagnostic pass; deleting historical tooling does not require reinterpreting those recorded results as new phone tests.

## Protected material

- **Current mannequin authoring:** retain all of `blender/animations/mannequin/`, including immutable `original-party.blend`, the current `mannequin.blend`, scripts, previews and manifest. The preserved original is a checked animation input, not an unused character mesh. Retain the runtime JSON, its source hashes and the active three sound generators/resources.
- **Milestone history and licences:** retain the [bridge checkpoint record](milestones/bridge-prototype.md), its existing named tags and their required LFS objects. The merged bridge and unmerged two-leader pilot are different sources. A tag preserves references and pointers; it is not proof of an independent offline asset backup. Do not rewrite history, move tags or prune LFS objects as part of this proposal.
- **Verification and release evidence:** retain source-bound records under `docs/reviews/`, historical decisions and the release/verification sections of the prototype plans. Preserve private archives, dSYMs, upload/check receipts and recordings outside Git. No signed release, tester membership, app data or existing worktree is a cleanup target.
- **Shared runtime and checks:** retain input authority, neutral/capture gates, lifecycle policy, collision, combat, camera, environment visibility, animation verification, Simulator routes and release tooling. Python's `cryptography` requirement is optional TestFlight tooling, not an unused app dependency.
- **Narrative and research:** the story bible and earlier design documents preserve established project decisions. Their historical status may be clarified, but this inventory does not authorise discarding them or claim that they describe the active anonymous hero.

## Exact approved asset path record

The following table records every removed file in the four approved directory sets, with payload sizes measured before removal. The approval does not cover unrelated files, checkpoints, evidence, `.local` directories or the current mannequin pipeline.

| Tracked path | Hydrated bytes |
| --- | ---: |
| `art/README.md` | 1,591 |
| `art/bridge/README.md` | 3,107 |
| `art/bridge/bridge-gameplay-v1.png` | 1,455,529 |
| `art/bridge/prompts.md` | 5,944 |
| `art/party/README.md` | 1,504 |
| `art/party/pawn-approaches.png` | 820,082 |
| `art/robot/README.md` | 5,029 |
| `art/robot/attribution.md` | 3,248 |
| `art/robot/bulk-studies/README.md` | 5,000 |
| `art/robot/bulk-studies/a-armoured-crawler.png` | 1,583,088 |
| `art/robot/bulk-studies/b-low-siege-bot.png` | 1,558,721 |
| `art/robot/bulk-studies/c-heavy-walker.png` | 1,594,606 |
| `art/robot/bulk-studies/prompts.md` | 6,659 |
| `art/robot/prompts-v3.md` | 9,210 |
| `art/robot/robot-bridge-scale-v3.png` | 1,559,198 |
| `art/robot/robot-design-v3.png` | 1,643,963 |
| `blender/assets/README.md` | 3,187 |
| `blender/assets/crawler/README.md` | 1,460 |
| `blender/assets/crawler/crawler.blend` | 92,370 |
| `blender/assets/hostile/README.md` | 1,143 |
| `blender/assets/hostile/hostile.blend` | 105,659 |
| `blender/assets/laura/README.md` | 1,596 |
| `blender/assets/laura/laura.blend` | 93,704 |
| `blender/assets/miki/README.md` | 1,516 |
| `blender/assets/miki/miki.blend` | 93,298 |
| `blender/assets/scout-drone/README.md` | 1,422 |
| `blender/assets/scout-drone/scout-drone.blend` | 94,199 |
| `blender/assets/spider-bot-heavy/CREDIT.txt` | 995 |
| `blender/assets/spider-bot-heavy/README.md` | 11,160 |
| `blender/assets/spider-bot-heavy/camera-b-preview.png` | 91,715 |
| `blender/assets/spider-bot-heavy/motion-preview.mp4` | 1,274,401 |
| `blender/assets/spider-bot-heavy/preview.png` | 375,158 |
| `blender/assets/spider-bot-heavy/scale-preview.png` | 436,880 |
| `blender/assets/spider-bot-heavy/spider-bot-heavy.blend` | 1,714,534 |
| `blender/assets/spider-bot/README.md` | 5,904 |
| `blender/assets/spider-bot/preview.png` | 282,371 |
| `blender/assets/spider-bot/spider-bot.blend` | 160,517 |
| `blender/assets/tom/README.md` | 1,693 |
| `blender/assets/tom/tom.blend` | 94,748 |
| `blender/levels/README.md` | 4,730 |
| `blender/levels/brooklyn-bridge.blend` | 132,036 |
| `blender/reference-exports/BrooklynBridge.swift` | 8,643 |
| `blender/reference-exports/BrooklynBridge.usdz` | 47,147 |
| `blender/reference-exports/BrooklynBridgeLayout.swift` | 2,390 |
| `blender/reference-exports/README.md` | 2,368 |
| `blender/reference-exports/RobotModelGeometry.swift` | 1,408 |
| `blender/reference-exports/acknowledgements.txt` | 995 |
| `blender/reference-exports/models/crawler.usdz` | 4,288 |
| `blender/reference-exports/models/hostile.usdz` | 16,708 |
| `blender/reference-exports/models/laura.usdz` | 7,086 |
| `blender/reference-exports/models/miki.usdz` | 6,096 |
| `blender/reference-exports/models/scout-drone.usdz` | 7,239 |
| `blender/reference-exports/models/spider-bot-heavy.usdz` | 23,943 |
| `blender/reference-exports/models/tom.usdz` | 6,425 |
| `blender/reference-exports/sounds/assault-rifle.wav` | 37,088 |
| `blender/reference-exports/sounds/dome-break.wav` | 52,964 |
| `blender/reference-exports/sounds/dome-down.wav` | 35,324 |
| `blender/reference-exports/sounds/dome-low.wav` | 37,088 |
| `blender/reference-exports/sounds/dome-ready.wav` | 39,734 |
| `blender/reference-exports/sounds/dome-up.wav` | 44,144 |
| `blender/reference-exports/sounds/guard-leg-break.wav` | 37,088 |
| `blender/reference-exports/sounds/guard-warning.wav` | 31,796 |
| `blender/reference-exports/sounds/long-rifle.wav` | 97,064 |
| `blender/reference-exports/sounds/minigun-spin.wav` | 51,200 |
| `blender/reference-exports/sounds/minigun.wav` | 14,156 |
| `blender/reference-exports/sounds/rifle.wav` | 70,604 |
| `blender/reference-exports/sounds/shotgun.wav` | 88,244 |

## Exact approved tooling path record

These 19 historical files are retired with their assets. The replacement privacy helper is new active code and is outside this removal list.

| Tracked historical path | Bytes |
| --- | ---: |
| `blender/extensions/lauder_levels/__init__.py` | 1,906 |
| `blender/extensions/lauder_levels/background.py` | 10,197 |
| `blender/extensions/lauder_levels/blender_manifest.toml` | 608 |
| `blender/extensions/lauder_levels/common.py` | 10,921 |
| `blender/extensions/lauder_levels/exports.py` | 16,452 |
| `blender/extensions/lauder_levels/interface.py` | 20,876 |
| `blender/extensions/lauder_levels/layouts.py` | 14,733 |
| `blender/extensions/lauder_levels/lights.py` | 10,188 |
| `blender/extensions/lauder_levels/looks.py` | 16,498 |
| `blender/extensions/lauder_levels/models.py` | 20,122 |
| `blender/extensions/lauder_levels/occlusion.py` | 16,096 |
| `blender/extensions/lauder_levels/robot_geometry.py` | 5,321 |
| `blender/extensions/lauder_levels/shadows.py` | 4,179 |
| `blender/level-exports.json` | 3,258 |
| `blender/scripts/add-model.py` | 1,919 |
| `blender/scripts/check-model.py` | 1,652 |
| `blender/scripts/export-level.py` | 1,699 |
| `blender/scripts/export-model.py` | 1,772 |
| `blender/test_lauder_levels.py` | 45,585 |
