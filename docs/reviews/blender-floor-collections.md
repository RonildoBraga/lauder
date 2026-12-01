# Saved floor Collections and review safeguards

Codex — implementer. Follow-up to [#329](https://github.com/RonildoBraga/lauder/issues/329) / [PR #331](https://github.com/RonildoBraga/lauder/pull/331), checked on 1 December 2026 at implementation/capture commit `62b642b5fb7e9e6a44e9189429a397f37eae04ba`. Later documentation/evidence updates do not change those inputs. The maintainer approved making the preview's complete building, floor Collections and isolation presets permanent. The [initial migration report](blender-world-authoring.md) remains evidence for its original source; this report records the follow-up separately.

## Saved source

| Artifact | Value |
| --- | --- |
| Authored `house.blend` | 480,470 bytes |
| Source SHA-256 | `ff138cdbe717771f3b170bb2a94e282f922e7b744b5ac0977b0e8ac52572da4c` |
| Runtime JSON SHA-256 | `240d28e4e710fcda1bd1c1934849abf5c1edfbe41f8d5983095c525d820ce737` — unchanged |

The [authored source](../../blender/levels/house/house.blend) retains all 408 objects / 182 visual nodes, geometry, materials, stable IDs, parent transforms and render flags. Collections provide Outdoors, Cellar, Ground floor, Upper floor, Roof and the two stair connections. Semantic and runtime-presentation helpers are separate and hidden in the editor. No new organisation framework or helper command is introduced.

The saved default is **All levels**, with every physical wall and roof enabled. **Cellar only**, **Ground only** and **Upper only** isolate the corresponding floor and relevant stairs. These are editing views; Swift still owns in-game visibility. The [house guide](../../blender/levels/house/README.md#inspect-by-floor) owns the UI instructions.

![Authored house opened with All levels and floor Collections](blender-floor-collections/all-levels.png)

## Export and source verification

- **PASS:** fresh headless reload of the saved file, all four View Layers and byte-identical runtime JSON under each preset.
- **PASS:** nine portable level tests and 26 independent Blender/CLI controls. Controls verify saved Collection paths/defaults, floor isolation, complete export under hidden/excluded editor groups, restoration after success and rejected mutations, owner-linked edits, shader/shape rejection and source-path aliases.
- Hidden editor Collections initially exposed unevaluated transform caches after reload. The exporter now temporarily enables complete-scene evaluation, preserving runtime `hide_render` flags, then restores the editor's collection/layer/object state in `finally`. The saved source is never changed by export.
- **PASS:** current runtime snapshots contain the same 133 house boxes and 26 workshop boxes as before. Genuine house/workshop re-bakes preserve encoded PNG hashes, frame/instance metadata and logical page allocations exactly. Hero/sentry inputs and images are unchanged and validate against current sources.

The current [world receipt](../../blender/levels/house/manifest.json) and capture receipts bind the new source and producer files. This is an authoring organisation change with unchanged runtime geometry, not another map or visual redesign.

## PR review findings

The four Copilot findings on #331 are addressed with regression coverage:

1. Reject same-path, hard-link and symlink destinations before an export can overwrite its source.
2. Require exact exported stair X alignment to match the Swift reader.
3. Require exactly one section ancestor owner for every non-site tracked house box in portable and native validators; reject missing and overlapping owners.
4. Validate both packaged definitions before constructing any world/input/simulation consumer. Missing, malformed or invalid presentation data shows the existing failure guidance rather than crashing or selecting a fallback layout. Repeated view tasks retain one successful world and do not silently retry failure.

An independent read-only review found no further actionable issues, including nested visibility restoration and thrown-body cleanup. Claude review is still requested separately.

## App verification

- **PASS:** full `./scripts/check`, including formatting, sampler compile, app build and hosted Swift Testing. Native-test interval: 162.695 seconds. New tests cover invalid/missing definitions, presentation-only failure, construction ordering, failed retry suppression and one stable successful world, plus missing/overlapping section owners.
- **PASS:** Release build and independent Bundle audit: exact checked JSON, three manifests and eight scene PNG pages.
- **PASS:** five input-driven rendered routes, **36 steps / 9,694 frames**, with actual scene bindings verified every frame:

| Route | Steps | Frames |
| --- | ---: | ---: |
| `outdoor-cutaway` | 6/6 | 1,760 |
| `outdoor-journey` | 8/8 | 5,248 |
| `outdoor-pursuit` | 4/4 | 1,284 |
| `outdoor-recovery` | 4/4 | 146 |
| `outdoor-wall-contact` | 14/14 | 1,256 |

These repeats cover mission completion and both stairs, cross-floor pursuit, sustained exterior wall contact, sealed cutaways and Pause/Resume/Restart. The other route results remain attributed to the initial migration; this follow-up does not relabel them as rerun.

- **PASS:** actual no-argument Release startup shows the loaded world with the expected scene-sprite header.
- **PASS:** separate in-place Release test copies containing malformed JSON and valid-layout/invalid-presentation data both stay alive and show failure guidance without world or controls. The original Release resource bytes remain unchanged and the normal app is restored afterward; no uninstall occurred. Settled screenshots establish these UI outcomes, not a cold-start duration.

![Normal Release startup after the authoring follow-up](blender-floor-collections/release-startup.png)

![Invalid presentation data shows guidance before world construction](blender-floor-collections/invalid-presentation.png)

The [prototype plan](../prototype-plan.md#verification-status) owns remaining review/delivery status.

No merge or phone/TestFlight delivery is assigned. Build **0.1.0 (59)** is unchanged. Physical controls and sustained phone memory/frame pacing remain separate evidence; [#323](https://github.com/RonildoBraga/lauder/issues/323) remains outside this follow-up.
