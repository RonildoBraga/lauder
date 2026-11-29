# Lauder — outdoor house prototype

**Updated:** 30 November 2026. **Tracking:** [cellar mission #272](https://github.com/RonildoBraga/lauder/issues/272); [committed thrust #270](https://github.com/RonildoBraga/lauder/issues/270); [outdoor #263](https://github.com/RonildoBraga/lauder/issues/263); previous dungeon [#243](https://github.com/RonildoBraga/lauder/issues/243).

## Sprite depth and motion follow-up — in progress

After testing build 55, the maintainer reported **“It worked. Can we fix the floor clipping and add the missing sprite animations for walking, guarding and dodging next?”** (project chat, 30 November 2026; no public permalink). [#303](https://github.com/RonildoBraga/lauder/issues/303) assigns this bounded follow-up on frozen preview source `2fb6d1a`. Preserve that release worktree, archive and evidence. [ADR 0026](decisions/0026-capture-matched-sprite-depth.md) records the working implementation and supersedes earlier pending-delivery wording; [#280](https://github.com/RonildoBraga/lauder/issues/280) and [#281](https://github.com/RonildoBraga/lauder/issues/281) retain broader visual and physical gates.

Replace the zero-depth hero card with textured geometry matching the same captured 21 mannequin/equipment boxes. Fixed-camera projected UVs preserve the baked colour/alpha appearance while normal 3D depth can resolve floors and scenery. Geometry is presentation only: input, collision, stair movement, contact, stamina, action phases and authoritative clocks remain unchanged. No large depth bias, custom shader, engine, dependency or new artwork is assigned.

Expand the schema-2 capture to **416 frames** over eight headings: idle 1, run 12, slash 13, walk 12, held Guard 1 and Dodge 13 samples per heading. Guard uses the Stage's braced pose, fixed shield centre and fitted arm sockets. Moving Guard composition remains diagnostic; the still does not establish correct guarded walking. Backward/strafe, reactions, other attacks and death remain explicitly unsupported. Action samples use existing accepted phases, and locomotion uses displacement rather than a new animation clock.

Fixed clip/heading rendering canvases, world scale and projected ground origin remain unchanged. Only transparent margins may be cropped for packing; explicit source crops, derived pivots and rebased landmarks must preserve registration without resizing or recentering. Keep the **32 MiB logical RGBA** runtime cap, maximum 2048-pixel page dimensions, runtime tier 128, optional offline tier 256 and no mipmaps. Page count is a packing result rather than a fixed two-page contract. Logical bytes are not measured texture residency or phone performance.

**Intermediate evidence:** measured lossless packing retains all 416 frames at unchanged scale in three pages: **33,395,968 logical RGBA bytes (31.85 MiB)**, within the fixed cap. The packing border is one fully transparent pixel inside each frame, with source padding 4, colour bleed 2 and no mipmaps unchanged. A native build-for-testing passes. The first expanded attempt exceeded the budget and was not published; a subsequent capture hit an optional-metadata validator error, now corrected, and a fresh frozen capture is underway. These are intermediate results, not a passing final payload, native test suite or raster-depth claim.

Remaining implementation gates are **pending**. Do not treat code changes or old build-55 evidence as passing them:

- Freeze source and perform a fresh six-state capture; validate exact pixel inputs, actual decoded alpha/crops, projected pivots, 21-box geometry, phases and page budget. Preserve the saved Blender sources and open artist session.
- Verify actual Stage assembly parity, metadata/resource mutations and all existing native checks. Unsupported moving Guard must stay visible in diagnostics.
- Demonstrate capture-matched depth/registration on ground, upstairs, cellar and ramps, including front/behind scenery, original flat-card failure and a deliberately incorrect depth control. Inspect actual rendered results rather than substituting metadata arithmetic.
- Run ordinary sprite gameplay routes for walking, sprinting, held Guard, Dodge, combat, stairs, Pause/recovery and Retry; verify actual Release startup and diagnostic exclusions.
- Request Claude's independent implementation/evidence review on the prepared PR, address actual findings and check CI. A review request is not a completed review.

No follow-up merge or new upload is assigned here. Colour matching, physical controls/readability, GPU residency and sustained phone performance still require their own evidence.

## Internal TestFlight build 55 — delivered and user tested

The maintainer's earlier **“lets keep the sprite approach and deploy to my phone”** assignment delivered version **0.1.0 (55)** from frozen source **2fb6d1afe691021b09d3f343a647089f447d8fc4** in [PR #301](https://github.com/RonildoBraga/lauder/pull/301). This is an unmerged review-branch preview; main and build 54 remain the 3D comparison. [PR #302](https://github.com/RonildoBraga/lauder/pull/302) preserves its [source-bound delivery record](https://github.com/RonildoBraga/lauder/blob/29bfbbe9ddec70181bc9a0aabd8f5a14234a02fe/docs/reviews/sprite-phone-preview.md).

That delivered atlas has idle/run/slash only; unbaked locomotion uses labelled run approximations, while Guard, Dodge, reactions and death use diagnostic idle pictures. Dodge never selects slash. Only the hero plus baked sword/shield become sprites; enemies, world and warnings stay 3D. Startup failure blocks simulation/input with guidance rather than an invisible hero or silent 3D fallback. Debug control/calibration, faults and traces remain outside Release.

The source-bound archive workflow reruns and passes the complete check on clean `2fb6d1a`. All ten ordinary Debug sprite routes pass in 342.923 seconds with matching source receipts; independent review audits 16,133 frame/trace pairs, 8,838 opponent rows, 231 source files and 16 actual JPGs. Exact-source [Check299](https://github.com/RonildoBraga/lauder/actions/runs/46298230422), hosted review and source/evidence reviews are clear. Signing, archive/symbols and resource integrity pass. Actual no-argument Release Simulator startup shows the hero sprite and mixed-rendering banner; interactive Release Guard/combat did not complete because desktop automation could not obtain a usable window. Debug Guard evidence is not Release control proof.

**Delivery verified:** Apple readback at 06:18:52 AEDT on 30 November 2026 confirms COMPLETE processing, zero upload errors, VALID/unexpired, INTERNAL_ONLY and IN_BETA_TESTING. Existing intended testers retain access with unchanged group/tester membership; exact en-AU notes and build relationship are read back. The final release-integrity audit passes **502 assertions**. No additional invitations, app uninstall or public App Store submission occurs. The maintainer subsequently reports **“It worked”**. This is positive gameplay feedback, not measured sustained performance or exhaustive physical-control acceptance. The original floor/weapon-depth failure and unaccepted colour match remain in the [P2 report](reviews/p2-sprite-presenter.md); #303 addresses a new candidate rather than rewriting that history.

## Post-test follow-up — previous pilot chronology

After delivered build54 the maintainer reported “I tested and it worked, can you continue with what is next and resolve and close all the issues” (project chat, 29 November 2026; no public permalink). Record this as positive user testing, without inventing measured frame pacing or exhaustive input/lifecycle coverage.

The completed outdoor, lunge, mission and P0 comparison trackers [#263](https://github.com/RonildoBraga/lauder/issues/263), [#270](https://github.com/RonildoBraga/lauder/issues/270), [#272](https://github.com/RonildoBraga/lauder/issues/272) and [#278](https://github.com/RonildoBraga/lauder/issues/278) are closed. Their previously pending Claude replies and integration gates are satisfied by actual linked reviews, #291/#294 and build54. Research/review request [#277](https://github.com/RonildoBraga/lauder/issues/277) is also complete; this does not complete or adopt unimplemented sprite stages.

[#295](https://github.com/RonildoBraga/lauder/issues/295) fixes a separately reproduced two-guard convergence deadlock. At both ends of both stairs, all twelve constructed two-guard fixtures stall for at least 17.9 seconds on the old shared central waypoint; all twelve single-guard controls progress. Source **99eae3ba19ff9e9b3f0acd8395496a4b4befb90c** instead retains a collision-clear, width-clamped entry lane. Routing, occupied-body clearance, on-ramp movement, combat timing/speeds and freely usable player traversal remain authoritative. All 24 comparison fixtures now engage, with at most 0.35 seconds of mutual idle time; valid queues behind an attacking guard still wait and resume after movement/reversal. This is not claimed as a reproduction of Claude’s original incomplete random case.

The full standard check passes on that clean source (**119.637 seconds native**), including all ten input routes. The complete portable navigation suite passes thirteen functions / thirty-one expanded cases; an old-navigation negative control fails sixteen assertions across all eight new parameter cases. All ten actual Simulator recordings pass on the same clean source, with source/file hashes and per-opponent traces retained privately. Pursuit passes 4/4 in 21.881 seconds; pressure passes 4/4 in 24.334 seconds with both guards descending/attacking, 5/5 visible preparation cues and real defeat/Retry. Strict grip gates pass throughout. Actual adjacent-landing and two-guard cellar frames were inspected. Independent source review found no actionable finding; exact-head CI, requested Claude review and integration remain separate gates. This later status documentation changes no app, tests, tooling or resources from the verified source. The fix is not claimed as another TestFlight upload or measured phone result.

The maintainer then explicitly answered **“Resume the sprite pilot”** (same project chat/date; no public permalink). This resumes the previously approved bounded P0–P2 comparison after the successful pose-only preview. [P1 #279](https://github.com/RonildoBraga/lauder/issues/279) captures the existing mannequin and assembled equipment, with one actual travel cycle and phase-driven slash; [P2 #280](https://github.com/RonildoBraga/lauder/issues/280) follows only after its capture/metadata gates pass. Each keeps a separate PR/review and stops/reports a failed gate. Existing 3D stays the control and production default; there is no new art assignment or sprite-adoption claim. [#281](https://github.com/RonildoBraga/lauder/issues/281) remains the separately gated phone/adoption proposal. Earlier paused-stage records below are historical and do not override this resumption.

The landing correction is now integrated by [#297](https://github.com/RonildoBraga/lauder/pull/297) as **25ad66a4e48541a7eb44992d794d8f86c326cbc7**, with the exact reviewed `cce360e` tree and passing [CI290](https://github.com/RonildoBraga/lauder/actions/runs/46252326988). #295 is closed; the original incomplete random case can be reopened with its full state if a distinct defect remains. No additional pursuit speed or Focus control change is assigned.

### Resumed P1 bake — captured and validated

The dedicated [sprite production folder](../sprites/README.md) owns the recipe, offline Swift sampler, headless Blender baker, packing and validation. The two canonical runtime PNGs and one manifest live only in `apple/sources/content/sprites/`. The saved Blender rig/Actions and their checked pose export remain the animation source; the sampler reuses the current evaluated pose/grounding/arm fitting and assembled equipment. It introduces no additional gameplay clock or renderer.

Actual capture on the integrated base produces **208 frames**: eight idle headings, twelve run samples per heading and thirteen unique slash samples per heading, with phase endpoints referenced explicitly. Normal travel uses the existing run cycle. Fixed canvases per clip and heading preserve one world scale and ground origin across all 24 groups. The initial all-heading canvas recipe exceeded its limit at **51,214,656 logical RGBA bytes**; the documented grouping refinement retains every sample and the 128 tier in pages **2024×1928** and **1992×1432**, totalling **27,019,264 logical RGBA bytes (25.77 MiB)**. Encoded PNG sizes are 823,497 and 610,631 bytes, both below the repository's explicit-path LFS threshold. The 256-tier comparison is private and unpublished: 208 frames, seven pages, **96.81 MiB** logical RGBA bytes.

[Capture evidence](reviews/p1-sprite-bake.md) records unchanged saved-source/library hashes, actual renderer/settings readback, grounding/equipment markers, decoded alpha/bounds/pivots and the numeric Blender-camera projection audit. Nineteen image/metadata tests and eighteen shared contract tests pass. The implementer inspected all frames; root independently inspected the 24-frame black/white smoke sheets plus run and recovery phase sheets. This is not actual sprite-card registration, colour matching or texture-residency evidence.

The unsigned Debug app audit exposed Xcode's PNG conversion, including a second failed attempt with compression alone disabled. The actual copy tool also invokes conversion when stripping PNG text. With **both** `COMPRESS_PNG_FILES = NO` and `STRIP_PNG_TEXT = NO` in app Debug/Release settings, actual Debug and independently built Release PNGs/manifest match canonical SHA-256 hashes and dimensions exactly. Offline mutation checks cover both settings/configurations, and a new hosted bundle test preserves the same strict invariant.

The full shared check passes on clean source **743ba6f7cc3aba6503370c889bb422073fd791ea** (**119.733 seconds native**), including all ten native input routes and the new bundle test. Source/file hashes remain unchanged after checking. Independent source/asset review verified all 208 packed cells against original rendered pixels, every input hash, unchanged saved sources, alpha borders, phase/pivot metadata and public previews derived from the final atlas. Independent unsigned Release packaging passes; the later status documentation changes no application, test, resource or tooling bytes. [PR #298](https://github.com/RonildoBraga/lauder/pull/298) is merged as `3aad19e771fbeecfaa31e2ce218f5cb49886834d`; exact-head [CI292](https://github.com/RonildoBraga/lauder/actions/runs/46256397527) and the [independent final review](https://github.com/RonildoBraga/lauder/pull/298#issuecomment-7255062186) pass. #279 is closed completed. Claude was requested to review; no reply is inferred from the request. P2 still requires actual card/raster, occlusion, phase/weapon and loaded-texture evidence; P3 physical measurements/adoption remain separate. No game sprite presenter, new upload or production-art adoption is included in P1.

### Resumed P2 presenter — stopped at the depth gate

[PR #299](https://github.com/RonildoBraga/lauder/pull/299) preserves the bounded Debug comparison, frozen renderer `1c30b46`. The full check passes (121.040 seconds native), and all 225 static captures satisfy registration and negative-control gates with unchanged rule clocks. [Results and images](reviews/p2-sprite-presenter.md) separately record the failed floor/weapon depth and unaccepted colour match. Ordinary sprite gameplay, phone and adoption gates remain unaccepted; native rule routes and paused fixtures do not substitute for them. Default/Release stay 3D. The maintainer has been asked about retaining 3D characters or investigating another depth solution; no answer or expanded scope is inferred. The independent reusable P1 workflow fix is in PR #300. #280/#281 remain open for that decision.

### P1 provenance follow-up and P2 outcome

Claude independently confirmed the P1 bake and [found overly broad source hashes](https://github.com/RonildoBraga/lauder/pull/298#issuecomment-7255177716). The focused follow-up separates 11 exact pixel inputs from 12 historical source records; both remain frozen during capture. Native tests compare all 208 current Stage samples, bones/sockets, exact visible model membership, proxy/equipment transforms and bounds, opaque ancestry and material state. Actual hidden/extra/duplicate, transform, shifted-mesh, opacity, wireframe and equipment mutations fail. Arbitrary topology remains outside the guard. The full check passes on clean `2e63c2e` (**118.822 seconds native**), with unchanged source hashes. Only this reusable validation work is included in the focused follow-up; it contains no SpritePilot renderer.

The actual refreshed capture is at `2dfd5fb` (11:45:10–11:45:41 UTC), distinct from original P1. Both PNGs and all 208 frame records remain identical; provenance truthfully records that newer real bake. No schema-only migration is presented as an old capture.

The separate [P2 comparison](reviews/p2-sprite-presenter.md), source `1c30b46`, passes the full check (**121.040 seconds native**) and all 225 static lossless captures: 72 positive clip/heading/floor cases plus three raster negatives. Rule clocks remain 0. Colour restoration after a white pass succeeds, while exposure matching remains unaccepted. The zero-bias upright card places opaque pixels below the floor in 200/208 frames; a large fixed bias would compromise depth ordering. P2 therefore stops at the failed depth gate, retaining 3D. It has not passed ordinary sprite gameplay/contact, phone or adoption gates. The maintainer has been asked whether to retain 3D characters or investigate a different depth solution; no answer or new architecture approval is inferred. #280/#281 remain open for that decision, with the experimental source preserved in draft PR #299.

## Free traversal and persistent pursuit — integrated

The maintainer directly clarified: “the stairs or any path should not be blocked, the map if free to walk but walking without care is dangerous because the enemies will chase and fithting multiple anemies will get the player killed” (project chat, 29 November 2026; no public permalink). [Issue #293](https://github.com/RonildoBraga/lauder/issues/293) records ownership and review. This replaces the combat stair gate and isolated encounters below. Claude’s earlier invisible-reset proposal is review advice, superseded by the direct pursuit requirement.

The existing house, two guards, shared action clock, circular collision and authored door/stair connections remain. Each actor owns its floor/ramp location. The hero can walk/sprint/dodge/fight through a ramp with ordinary action timing; every guard follows real portal routes and retains health, alert and owed recovery for the life. Both guards can attack concurrently. Compatible surfaces, elevation clearance and scenery govern contact and body separation; stacked floors cannot exchange hits. Alerted endpoint-floor threats remain visible throughout a ramp crossing or reversal, with translucent overhead supporting slabs and height-tagged warning patches covering legal lunge travel. Retry keeps only the earned shortcut; Restart resets the run. No additional art, engine, enemy type, input action or general AI framework is introduced.

[PR #294](https://github.com/RonildoBraga/lauder/pull/294) is merged as **a1145b8e1804c102179aca1c42a923aae958a799**, with the same tree as reviewed **b37527de264efaafc39e6b6cfa379874d35b03a4**. The complete standard check passes on the reviewed source (**118.018 s native**), including all ten input routes, 20/30/59/61 Hz pressure coverage, 42/45/48-degree stair entry/return checks, actual enabled landing actors/supporting slabs and the unchanged strict grip gate. The normal-main archive-bound check passes separately (**118.387 s native**). An earlier portable navigation probe passed nine tests/fourteen cases; the final native check includes the added connected-floor and diagonal-wobble cases. Focused multi-target, target-selection, opacity and route regressions pass. The collector’s eight offline tests pass and its negative control detects the missing per-opponent trace. [Exact-head CI285](https://github.com/RonildoBraga/lauder/actions/runs/46245273841) is green; hosted and scoped independent reviews have no outstanding blocker. [Main CI286](https://github.com/RonildoBraga/lauder/actions/runs/46246505537) also passes on exact merged source `a1145b8`.

All ten actual Simulator scenarios pass. Nine unaffected recordings on `3bf7603` retain unchanged route/gameplay source; the corrected pressure recording on `b37527d` passes in **23.917 s**, with **6/6** observed preparation cues, **2,074** per-opponent rows and real defeat/Retry. Both guards reach the cellar and attack; strict grip checks pass throughout. The inspected adjacent-landing capture shows the guard, supporting slab and unobscured hero. Earlier first-pass recordings on `550d688` and the corrected-source DEBUG waypoint failure remain preserved rather than relabelled as final successes. Non-DEBUG app source and resources are byte-identical to `3bf7603`; the later changed app file is DEBUG-only verification.

[Claude’s actual review](https://github.com/RonildoBraga/lauder/pull/294#issuecomment-7253609567) independently reports 400/400 pursuit arrivals and 30 simulated minutes with both guards without cross-floor hits, body overlaps, wall/floor violations or height jumps. [Follow-up #295](https://github.com/RonildoBraga/lauder/issues/295) retains one non-blocking six-second landing pause for seed/full-state diagnosis and later pursuit/Focus feedback. Constructed comparisons show that real occupied-ramp body queues can pause and resume; they do not establish the cause of Claude’s incomplete case. No speculative routing or balance change is included. Simulator/reviewer evidence does not establish physical-phone performance, comfort or enjoyment.

The earlier normal-main source `e97e91b` / build54 archive passed its bound checks, [Check282](https://github.com/RonildoBraga/lauder/actions/runs/46240498185) and an independent 227-assertion preaudit. It remains preserved and **unuploaded**; the present delivery uses a fresh archive bound to `a1145b8` instead. Historical integration/preparation and previous-build records below retain their original scope. P1/P2 sprite work remains paused; all world rendering is still fully 3D.

### Internal TestFlight build 54

**Delivery status: available to the existing internal testers.** The existing maintainer authorisation covers internal TestFlight delivery of the reviewed merged stack and its verified pursuit follow-up. Version **0.1.0 (54)** is frozen on clean main at **a1145b8e1804c102179aca1c42a923aae958a799**. Lauder’s own app/bundle record and accepted/processing reservations were checked before choosing the unused build number and creating the fresh source-bound archive.

The complete source and archive-bound checks, exact-source CI and actual Simulator evidence are recorded above. Signing, archive and matching symbols are verified. Coordinator pre/post audits pass **227 / 398 assertions**; independent pre/post audits also pass **227 / 398 assertions**. The archive fingerprint remains unchanged after upload and the independent post audit completed at **09:36:51 UTC on 29 November 2026**. Private archives, symbols, receipts, full readbacks and recordings remain outside Git.

The single API-authenticated upload succeeded at **09:33:02 UTC on 29 November 2026**. Fresh Apple readback at **09:36:13 UTC** confirms **COMPLETE**, zero upload errors, **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING** and availability to the existing intended testers. Actual app/build and group/build/tester relationships are verified; original group and tester membership are unchanged. This verifies processing and access, not only upload-command success.

Exact **en-AU** testing notes were read back at **09:36:19 UTC**, with locale, actual related build **54** and availability verified again at **09:36:20 UTC**:

> Free traversal and persistent pursuit: stairs remain available during combat. The same alerted guards can follow through doors, upstairs and into the cellar, keeping their health and attacks. Entering another guarded room can bring both enemies into the fight.
>
> Recover the cellar package and return to the southwest street exit. Use spacing, Guard, Dodge and sprint carefully; using stairs preserves enemy state and committed attack timing.
>
> Please try escaping upstairs and into the cellar with a live guard, returning between floors, and drawing both guards together. Check Focus, hit feedback, simultaneous threat cues, Pause/Resume and Retry. Touch and supported controllers remain available. Phone comfort and performance still need your feedback.

Open **TestFlight → Lauder → Update** to play build54. Physical installation, touch/controller comfort, sustained phone performance and enjoyment await human feedback. Existing testers and user data are preserved; the authorised scope excludes additional invitations, app uninstall, pricing/availability changes and public App Store submission.

## Integrated prototype and TestFlight build 54 preparation

The maintainer instructed “Go ahead and check CI and Claude’s feedback on PRs #284, #285 and #288–290. Address anything outstanding, then merge the stack and deploy the latest build to my phone using TestFlight” (project chat, 29 November 2026; no public permalink). [Integration #291](https://github.com/RonildoBraga/lauder/pull/291) is squash-merged as `20c79ffff078fa4527ceaaf7e1ced9786d7aa7bf`; its tree exactly matches reviewed fixed source `b6c291e`. The 24 original stack PRs are closed explicitly as incorporated, preserving their original branches/heads and release evidence under the repository's squash-only/linear-history policy.

Claude's actionable quaternion finding is fixed and [#287](https://github.com/RonildoBraga/lauder/issues/287) is closed. Hosted integration review additionally found an outside sentry unable to return through the entrance. [The bounded actual-travel correction](reviews/sentry-return-recovery.md) passes ordinary-input positive/negative controls, full native checks (77.940 seconds), all eight current rendered routes and [Check279](https://github.com/RonildoBraga/lauder/actions/runs/46238295869); the hosted current-source recheck has no findings. The retreat route ends at100 health without healing/kill credit, after genuine return/disengagement and fresh re-entry. The unchanged strict grip diagnostic passes all eight. Earlier 14-mode comparison results remain separately source-bound.

Fresh API-key discovery found Lauder's own app record and selected unused **0.1.0 (54)**, checking accepted/processing reservations and unchanged existing internal tester groups. This preparation changes build metadata and status/evidence documentation only; app source/tests/resources match the reviewed integration. Normal clean-main archive will rerun the complete check and bind signing/archive/symbols and upload/processing/tester proof to the final frozen release source. Upload and availability are not yet claimed. No new sprite implementation, phone-performance acceptance or public App Store submission is assigned.

### Earlier pre-merge stair and structure review

[Issue #286](https://github.com/RonildoBraga/lauder/issues/286) tracks the maintainer's report that both stair entrances failed on a controller with a nearby uncleared enemy. Builds 52 and 53 have identical gameplay/input source. An existing active-encounter gate explains that case: the current flat combat owner cannot safely pursue or resolve contact across floors. The prepared fix retains this boundary and makes the reason visible with “Stairs blocked: fight or retreat.” Defeat the guard or retreat far enough for actual encounter disengagement; dodging beside the landing does not disengage it.

A separate entry-direction defect rejects 45° camera-relative input. The bounded correction accepts that approach while retaining floor/landing/lateral guards. Focused regressions exercise both diagonal approaches, upstairs/cellar round trips and both live-guard blocks. Native checks and rendered verification are recorded in the addressing PR. This review is not another release or merge assignment; the frozen build53 source/evidence remain intact.

[Sprite asset organisation](sprite-asset-pipeline.md) explains current all-3D rendering and proposes future capture tools plus a single runtime export location. P1/P2 remain paused. The maintainer subsequently approved [the exact legacy inventory](legacy-cleanup-review.md): 67 assets and 19 dependent bridge-only tool files are removed, while current mannequin inputs, shared checks, checkpoints and release evidence remain. [PR #289](https://github.com/RonildoBraga/lauder/pull/289) addresses Claude's quaternion finding [#287](https://github.com/RonildoBraga/lauder/issues/287). Full native checks and all 14 fresh continuous/held rendered routes pass, including the unchanged strict grip diagnostic. [Corrected results](reviews/quaternion-identity.md) remain separate from historical build53 measurements. Claude's recheck is requested; the stack is unmerged and no new release is implied.

## Pose-only P0 follow-up — verified and delivered

The maintainer directly assigned “Go ahead and test stepped poses with continuous body facing. Check Claude’s feedback on PR #283 first and address any findings, then show me the updated comparison in the simulator”, followed by “also deploy to my phone” (project chat, 29 November 2026; no public permalink). Codex checked PR #283, linked #277/#278 discussions and open `review-finding` issues before editing: no new Claude P0 response or labelled finding was present. The earlier proposal recommendations remain addressed; silence is not review approval.

The new comparison uses the same house/mannequin/camera/materials. Holding every pose with continuous facing still produces a natural reach failure in a live-clock probe, so the refinement announced to the maintainer holds **idle and locomotion** at 12 Hz and samples attacks, Guard, Dodge and hit/stagger reactions continuously. Facing, equipment and contact remain continuous; no stretching, new asset, rule or input change is introduced. Locomotion may be held while approaching/retreating inside an encounter too: “smooth actions” describes contact states, not every combat frame. Debug retains the continuous and original snapped comparisons.

The assigned phone delivery uses the existing API-authenticated reviewed-preview TestFlight workflow; its Release default must actually select the new `held` style, with a read-only Pause label reflecting the world’s actual style. This is a bounded visual preview, not a main/stack merge or sprite/art adoption. Existing build 52 stays available as the previous control. Discovery selected build 53 and accepted/processing reservations were rechecked before archive/upload. [Results and delivery record](reviews/p0-continuous-facing/README.md) distinguish performed checks, verified Apple availability and unverified physical acceptance. P1/P2 remain paused while this simpler alternative is evaluated.

### Internal TestFlight build 53 — available

Source **6fa555b381b3668236a8f27f04066e49b373f9c9**, [PR #284](https://github.com/RonildoBraga/lauder/pull/284), is frozen on the clean named preview branch. The exact-source full archive-bound check and [CI 272](https://github.com/RonildoBraga/lauder/actions/runs/46231279970) pass. All **14/14** rendered routes pass, and native paired inputs prove identical rules/camera/root plus exact contact-state body/grip samples. Held travel retains continuous facing; the extra snapped weapon-hand gap is gone, with the inherited left residual reported rather than hidden. The [source-bound results/captures](reviews/p0-continuous-facing/README.md) include all floors and the actual Release Pause version/mode, launched without Debug arguments.

Version **0.1.0 (53)** completed its single API-authenticated upload and Apple processing with **COMPLETE**, zero errors, **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING** and availability to the original intended testers. Actual app/build/version and group/build/tester relationships match, with unchanged membership. Exact **en-AU** notes and the actual related build are verified. Pre/post artifact audits pass **223 / 392** assertions; independent pre/post audits pass **224 / 393**. Signed archive, profile authority/expiry, matching dSYM, intended payload and full archive fingerprint are verified. This is availability, not observed phone installation or physical acceptance.

Open **TestFlight → Lauder → Update** and compare travel/turning with the smooth actions. Build 52 stays the prior control. Main/the stack remain unmerged, and P1/P2 remain paused. No new art/sprite system, tester invitation, public release, pricing change or uninstall occurred. No new Claude P0 review response was present before work/upload; a fresh request remains on #284. Independent and hosted reviews found no blocker. Private receipts, source-bound checks, archives/symbols and recordings stay preserved. This later documentation checkpoint changes no application, tests, tools or resources.

## Hybrid visual direction — P0 measured; contact gate failed

The maintainer requested a nostalgic hybrid of Blender-rendered sprites and the existing 3D RealityKit world, with research, feasibility/architecture review, incremental GitHub tasks and Claude's independent challenge before significant changes (project chat, 29 November 2026; no public permalink). [Review #277](https://github.com/RonildoBraga/lauder/issues/277), the [research proposal](research/hybrid-sprite-rendering-proposal.md) and [proposed ADR 0025](decisions/0025-hybrid-sprite-experiment.md) record that assignment. It authorises documentation/research/review requests, not camera-default changes, exporter/renderer implementation, new art, merge or another release.

Current-source and pipeline audit plus primary-source research are complete for the proposal. The camera already uses orthographic 35° pitch/45° yaw. The working recommendation is a bounded sprite-versus-stylised-3D comparison using the same mannequin and house, retaining continuous rules, shared phases, collision, elevation and input. Plane depth, alpha sorting, baked versus dynamic lighting/shadows, directional weapon/grip honesty, composed animation states and texture residency are early gates, not solved capabilities. No sprite pipeline or runtime/performance result is claimed.

[Claude’s actual proposal review](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251133813) found no blocker, with recommendations incorporated in PR #282 before implementation. The maintainer then explicitly assigned [P0 #278](https://github.com/RonildoBraga/lauder/issues/278): keep the chosen orthographic 35° / 45° camera, existing lighting/materials/no-authored-shadow baseline, and compare continuous 3D with eight drawn headings/12 Hz held base poses. Continuous props/live arm fitting, shared rules and all current state coverage remain authoritative. A mannequin-only visual basis avoids snapping weapon/contact geometry. This replaces P0’s redundant three-pitch study; historical Debug camera presets remain available.

Claude subsequently recorded a [relayed maintainer approval of the bounded P0–P2 pilot](https://github.com/RonildoBraga/lauder/issues/277#issuecomment-7251169768), quoting “Approve it” from the separate maintainer session (no public permalink). This is distinct from reviewer advice. Current work starts with P0; later stages depend on passing its gates and each keeps a separate PR/review. A failed gate stops dependent work. New art, merge, phone and TestFlight remain outside the pilot.

P0 source **e13a12fbb7fc0379dffd21a2d71d2a1df8cbd3e7**, [PR #283](https://github.com/RonildoBraga/lauder/pull/283), passes the complete standard check, a separate Release Simulator build, paired rule/root/camera/lifecycle tests and all seven existing rendered routes in each mode (**14/14**). [Actual results/captures](reviews/p0-visual-comparison/README.md) confirm eight drawn headings and held samples, but show up to **0.252 m right-hand separation** during a live enemy thrust (control right effectively zero) and larger left-hand residuals. The control itself already reports up to 0.056 m left residual; its cause is not resolved here. No stretching or rule/contact/asset retuning conceals either. **Stop dependent P1/P2 work on this failed contact gate**, request Claude’s implementation/evidence review, and isolate pose stepping from facing in any separately agreed revision. All current visual changes are Debug-selectable; Release defaults remain continuous. No phone/merge/release operation occurred.

## Cellar supplies mission — delivered preview

The maintainer accepted the recommendation to deliver the reviewed lunge and then make exploration purposeful with “Proceed with your recommendations” (project chat, 29 November 2026; no public permalink). [Issue #272](https://github.com/RonildoBraga/lauder/issues/272) tracks the separate mission branch. The initial assignment authorised bounded implementation and Simulator verification. After the build 51 delivery and mission handoff, the maintainer said “I tested and looks good, proceed with what is next”; the separate internal mission release is verified below. No main/stack merge is authorised.

Use the existing house, two local ground-floor sentries, stairs, cutaways and controls. A single `DungeonRun.suppliesRecovered` flag and pickup event represent the cellar package, including at full health; medical healing remains its existing independent one-use reserve. Completion requires that package and the ground-floor outdoor exit, with no mandatory kills or upstairs checklist. After clearing the workshop, the optional upstairs control operates the same west-door helper as the inside latch. That detour opens a rear route before the living-room fight; it is meaningful because the front living-room activation leaves the physically separate rear stair corridor quiet. Encounters activate locally rather than enforcing first-uncleared kill order, while retaining one active encounter, leash/reset rules and no enemy stair traversal.

Death Retry preserves only the opened shortcut and resets the package, healing, encounters and per-life visits. Restart also closes the shortcut. Separate simple package, medical, door-control and exit markers read the same rules; they own neither collision nor progress. No inventory grid, progression, extra action, AI framework, environment asset or dependency is added. [Gameplay walkthrough](gameplay-script.md) records the choices.

[PR #274](https://github.com/RonildoBraga/lauder/pull/274), application/test/tooling source **04cd61e6d21a89f275f91f5e02910bea2fd62292**, passes the full standard check, including the six new mission rules tests, marker/medical/reset renderer tests and all seven native real-input routes. The focused portable suite passes 27 tests across three suites. Independent diff review found no blocker.

All seven fresh rendered routes pass: direct journey **8/8, 88.2 s, 5,186 frames** (health 100, 14 hits/12 blocks, two clears, package/heal/shortcut, only ground/cellar, cues 14/14); shortcut **8/8, 76.8 s, 4,523 frames** (real death/Retry, retained door, then zero kills, package at health 100 and unused medicine, aggregate all floors, cues 10/10); defence 3/3, 10.0 s; recovery 4/4, 2.7 s; Focus 5/5, 26.4 s; Sprint 5/5, 6.8 s; lunge 4/4, 10.5 s. Every observed wind-up in every route had a cue. The two mission routes differ deliberately and are not speed/difficulty comparisons. [Inspected video/screenshots and detailed results](reviews/cellar-mission/README.md) show actual control/pickup/outcome states; private source-bound recordings/traces/checks remain preserved.

Native fixtures also prove later injury can use medicine left by the full-health pickup, no pickup through floors, once-only events, empty-handed exit rejection, closed rear-door collision, local guard-order independence and stair safety. Death Retry resets per-life progress and enemies; Restart closes the door too. [Check 263](https://github.com/RonildoBraga/lauder/actions/runs/46218511681) passes on mission documentation checkpoint `93328d4`, whose application, tests, tooling and resources match verified `04cd61e`. Independent and hosted mission/release reviews found no blocker. Claude’s review remains requested on #272/#274; no approval is inferred from silence. Physical controls/performance and mission enjoyment remain unverified. Main and the stack stay unmerged; build 51 contains the previous house objectives and build 52 now delivers this mission.

### Internal TestFlight build 52 — available

After the build 51 delivery and mission handoff, the maintainer reported “I tested and looks good, proceed with what is next” (project chat, 29 November 2026; no public permalink). The tested build and device were not specified. This positive feedback does not establish exhaustive controls, measured phone performance or verified acceptance of a particular build. [PR #275](https://github.com/RonildoBraga/lauder/pull/275) freezes source `06bf5d75eff4d267e19f5cc9dcfe3bd12620caaf` on clean `codex/cellar-testflight`. Only build **51 → 52** differs from mission checkpoint `93328d4`; application, tests, tooling and resources otherwise match verified `04cd61e`. Version remains **0.1.0**. Main and the stack stay unmerged.

Fresh discovery checked Lauder's own bundle ID and accepted/processing reservations before selecting 52. The API-authenticated archive reran the complete standard check and bound its receipt/log digest to the frozen source. [Mission Check 263](https://github.com/RonildoBraga/lauder/actions/runs/46218511681) passes on `93328d4`; [exact-source Check 264](https://github.com/RonildoBraga/lauder/actions/runs/46218992750) passes on the frozen release. Independent and hosted mission/release reviews found no blocker. Claude's requested mission review remains unanswered; no approval is inferred from silence.

The seven passing mission recordings remain bound to unchanged application/test/tooling source `04cd61e`, with exact results above. A fresh build 52 recovery recording passes **4/4, 2.5 s, 146 frames**, including Pause/release/resume/Restart. An inspected video frame visibly confirms **Lauder 0.1.0 (52)** in Pause; [the review evidence](reviews/cellar-mission/README.md#build-52-recovery-and-visible-version) includes that actual frame. It is Simulator identity proof, not phone installation or acceptance.

Independent pre/post-upload audits pass **193/371 assertions**. They verify clean source/check/archive identity, strict signature/profile authority and expiry, matching executable/dSYM, unchanged full archive fingerprint, internal-only export policy, the intended three WAVs and mannequin/provenance, and no retired models/authoring assets or DEBUG runner/camera overrides in Release. The pre-audit passed at **03:10:01 UTC**, and the final audit passed at **03:24:37 UTC on 29 November 2026**.

The single API-authenticated upload command succeeded at **03:22:09 UTC**. Apple readback at **03:24:27 UTC** confirms **COMPLETE**, **zero upload errors**, **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING**, and availability to the original intended internal testers. Actual app/version/build and group/build/tester joins match; group and tester sets are unchanged. Exact **en-AU** draft, localization and actual related-build notes are verified at **03:24:35 UTC**. No duplicate upload, tester invitation, public App Store submission, pricing/public-availability setting or group-membership change, app uninstall or merge occurred. Private archives, symbols, logs, API receipts, audits and recordings remain preserved.

Open **TestFlight → Lauder → Update**. The optional upstairs control becomes useful after the workshop fight: it opens the rear entrance before the living-room fight, and only that earned shortcut persists after death. Recover the package again after Retry and bring it outside; medical healing stays independent. Re-arm exhausted sprint by toggling Run off and on with touch/L3, or releasing and pressing Shift again. This documentation record changes no application, tests, tooling or resources from the frozen delivery source. Physical mission controls, sustained iPhone performance and enjoyment remain unverified; the next feedback should establish whether the goal is clear and the optional detour is useful.

## Committed thrust prototype — reviewed and delivered

After the delivered build 50, the maintainer responded “Looks good” and accepted the recommendation for a committed lunge with “Proceed with your recommendations” (project chat, 29 November 2026; no public permalink). [Issue #270](https://github.com/RonildoBraga/lauder/issues/270) tracks this narrow combat experiment. It supersedes the previous next-step wait for the purpose of this assignment; it does not establish exhaustive physical acceptance or assign the rest of the retired #245 balance proposal. Main and the signed build 50 source stay preserved. The later maintainer assignment authorises the lunge TestFlight delivery below; no merge is assigned.

The existing thrust retains 0.95 s preparation and 1.1 s recovery. During its 0.24 s active interval it attempts at most 2 m forward along its accepted direction, using the existing clock. Straight swept scenery collision and occupied-body separation shorten travel without sliding or accumulating a later movement burst. Current-floor obstacles include stair holes/undersides; enemies do not gain stair traversal. Contact uses the resolved fighter position and the same blade/action values, once per target/action. The sweep remains stationary. These are provisional tuning values to assess, not a claim that combat is balanced.

The tested human-oriented choices are perpendicular sidestep, directional Guard and timed Dodge. Ordinary straight backpedalling is unreliable against the thrust at 0.25–0.4 s reaction delays. The zero-delay retreat control case demonstrates spatial possibility, not an expected human response; create space or sprint to disengage before commitment. A missed lunge retains a real manually exploited recovery window. Existing hit flash, recoil and audio are reused; there is no parry, extra input, automatic counter or stun-lock system.

The cached wind-up envelope includes the maximum lunge travel and blade reach, retaining the existing target-disc padding, central cutout and conservative floor/scenery clipping. It describes a possible threat region, not exact promised contact, and does not follow the hero after commitment. The root and blade consume resolved rule state. Pause/input gates freeze the same action; resuming advances ordinary ticks without replaying paused motion, and Retry/Restart clear it through existing owners.

**Verified locally and ready for review:** [PR #271](https://github.com/RonildoBraga/lauder/pull/271), frozen application/test/tooling source **e6055dbfd87ec4627f6784274635adaee29c09a9**, passes the complete standard check. Independent and hosted source reviews found no blocker. Portable rule tests pass (69 across six suites); independent probes pass 36 event-aligned response cases plus 13 safety checks, and geometry probes pass 5,705 assertions. A wall-sliding negative control fails the actual-thrust regression. Native tests include actual warning mesh/certificates/caching and mid-lunge Pause/neutral gates/Retry/Restart. The renderer fixture now uses real Focus instead of guarding away from the enemy, retaining its exact phase/health assertions.

All six fresh rendered routes pass: lunge 4/4 (10.3 s, 596 frames; cues 2/2), defence 3/3 (10.0 s; cues 2/2), journey 9/9 (107.2 s, 6,314 frames; cues 14/14), recovery 4/4 (2.6 s), Focus 5/5 (24.2 s; cues 6/6), Sprint 5/5 (6.8 s). The new route actually blocks, sidesteps a moving thrust and requests a counter, ending at health 100/enemy 144 without Retry. The journey retains both guards, every floor, real healing and the shortcut. [Inspected video frames and detailed results](reviews/committed-thrust/README.md) preserve the visible preparation/travel/counter. Raw evidence remains private. Documentation after this source changes no app, tests, tooling or resources.

[Claude’s actual review](https://github.com/RonildoBraga/lauder/pull/271#issuecomment-7249591290) finds no blocker: attack-specific responses win while backing off from every attack loses. [Check260](https://github.com/RonildoBraga/lauder/actions/runs/46211165316) passes on c8da111. The maintainer subsequently approved internal TestFlight delivery and the separate mission prototype in #272. Guard regeneration and stronger hit reactions are non-blocking follow-up proposals; they are not silently added to this release. Main remains unmerged. Simulator correctness does not establish phone comfort/performance or enjoyment.

### Internal TestFlight build 51 — available

The maintainer approved delivery of the reviewed lunge while assigning the separate mission in #272 (project chat, 29 November 2026; no public permalink). [PR #273](https://github.com/RonildoBraga/lauder/pull/273) freezes source **ad30e764f788ce2ea728b0692619243ac15c224a** on clean `codex/lunge-testflight`. Its differences from c8da111 are build **50 → 51** and four documentation clarifications of Claude’s actual review and human-reaction limits; application, tests, resources and tooling are unchanged. Version remains **0.1.0**. Main and the stack remain unmerged.

Fresh discovery checked Lauder’s own bundle ID and accepted/processing uploads before choosing the unused number. API-authenticated signing/archive reran the complete standard check and bound its receipt to the frozen source. [Check261](https://github.com/RonildoBraga/lauder/actions/runs/46217306668) passes on that exact source. Claude’s lunge review, hosted review and independent release-source review have no blocker. The six passing lunge recordings remain bound to unchanged e6055db application/test/tooling source; their exact results are above.

Independent pre/post-upload audits pass **191/361 assertions**, checking clean source and check receipts, strict signature/profile authority and expiry, matching executable/dSYM UUIDs, full archive fingerprint, fixed internal-only distribution, the three intended WAVs and 17-bone/13-clip mannequin/provenance. No legacy models/authoring assets or DEBUG runner/camera overrides enter Release. The signed archive fingerprint is unchanged after upload.

The single upload finished **COMPLETE** with **zero upload errors**. Apple readback at **02:59:03 UTC on 29 November 2026** confirms **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING**, and available to the original intended internal testers. Actual app/version/build and group/build/tester relationships match; group and tester sets are unchanged. Exact **en-AU** notes and their actual related build are verified at **02:59:10 UTC**. The independent final audit passed at **02:59:14 UTC**. No tester invitation, public App Store review, pricing/availability change, app uninstall or merge occurred. Private archives, symbols, checks, API receipts and audit reports remain preserved.

This release contains the committed lunge and the previous exploration checklist, **not the new mission in #272/#274**. Use sidestep, directional Guard or timed Dodge against the thrust; release Guard to recover stamina. The zero-delay retreat fixture is not a human guarantee. Guard regeneration and mechanical hit interruptions remain separate non-blocking proposals. Physical phone acceptance was pending at delivery. After this delivery and the mission handoff, the maintainer reported “I tested and looks good, proceed with what is next”; the tested build and device were not specified. It is positive feedback, not exhaustive control coverage, measured phone performance or verified acceptance of a particular build.

## Outdoor and layered-house prototype — delivered preview

The maintainer accepted the bounded outdoor/house recommendation after build 49. [Issue #263](https://github.com/RonildoBraga/lauder/issues/263) tracks sprint, outdoor discovery/return routes, one plausible house with ground/upper/cellar levels, and automatic roof/wall cutaways. [ADR 0024](decisions/0024-outdoor-house-prototype.md) records the explicit scope and the authoring decision. Claude’s independent core implementation review passes; his focused readability follow-up is implemented and ready for recheck in #266/#267. Internal TestFlight 0.1.0 (50) now delivers the slice; physical acceptance remains separate.

Implementation follows the assigned steps: shared sprint intent/resource rules; level-aware shared layout and traversal; separate environment presentation with floor/obstruction visibility; native and rendered validation. TestFlight 0.1.0 (50) is available; main/the preview stack remain unmerged.

### Verified implementation and Simulator evidence

[PR #265](https://github.com/RonildoBraga/lauder/pull/265), application/test/tooling source **83fdcdd15fa54ae5a3cd25ea8791944d2e263d36**, passes the complete `./scripts/check`, including native input/lifecycle, layered collision/triggers, continuous stair traversal and real command routes. The corresponding [Check251](https://github.com/RonildoBraga/lauder/actions/runs/46203625283) passes on the same application/test/tooling source. Those core checks preceded the separately verified build 50 delivery below.

All five fresh rendered routes on that source pass:

| Route | Result | Visible/observed wind-ups |
| --- | --- | --- |
| outdoor-journey | 9/9, 104.8 s, 6,199 frames | 13/13 |
| outdoor-defence | 3/3, 10.0 s, 569 frames | 2/2 |
| outdoor-recovery | 4/4, 2.7 s, 141 frames | 0/0 |
| outdoor-focus | 5/5, 25.2 s, 1,442 frames | 8/8 |
| outdoor-sprint | 5/5, 6.8 s, 387 frames | 0/0 |

The journey actually fights both sentries (14 hits/11 blocks), visits ground/upstairs/cellar, reaches elevations +3/−3 m, heals a real injury, opens/returns through the service shortcut and reaches the outdoor exit at health 100 with no Retry. Recorded roof hiding and wall cutaways occur during travel. Upstairs and cellar captures/video frames were inspected: the occupied upstairs floor remains visible; cellar overhead floors and unrelated upper stairs disappear while outdoor terrain remains. Captures are asynchronous; their mark names are not exact pose timestamps.

Sprint proof compares ordinary and faster displacement with real stamina expenditure, reaches actual zero, keeps Sprint held continuously through exhaustion and verifies ordinary movement until release. The defence route records one block and one timed evasion at health 100; Focus wins with seven hits/eight blocks and releases selection on the clear; recovery performs the native Pause/release/resume/Restart path.

Independent implementation reviews caught and fixed unsafe stair-hole/landing geometry, occupied-upper-floor hiding, unrelated stairs in the cellar, and an incomplete exhaustion test. The hosted review found a queued Attack/Dodge surviving stair entry; the handoff now clears buffered combat without resetting the action clock. Its real-input regressions use sufficient stamina and fail when only that correction is removed. The final portable spatial proof passes 13 tests/19 expanded cases; the full native check includes both queued-action cases. The hosted thread is answered and resolved.

[Claude's plan review #264](https://github.com/RonildoBraga/lauder/issues/264) has explicit responses: layered floors, visible-threat protection, short fades, temporary travel-facing and sentry disengagement/reset are implemented; the single shared Swift greybox, projection queries and separate immediate-Dodge/Sprint controls are reasoned alternatives recorded in [ADR 0024](decisions/0024-outdoor-house-prototype.md). Claude’s [independent review of 83fdcdd](https://github.com/RonildoBraga/lauder/pull/265#issuecomment-7247823351) reran all five routes successfully and accepted the recorded alternatives. Three non-blocking readability findings are tracked in [#266](https://github.com/RonildoBraga/lauder/issues/266): outcome-button contrast, cellar context and HUD size. That focused follow-up remains separate from the verified core. #264’s accepted-plan review is complete; the build 50 delivery satisfies Claude’s stated merge/delivery closure condition.

**Limits:** one fully resident site and one house; sequential ground-floor sentries; no stair combat/sprint, enemy stair pursuit, arbitrary terrain, falling or foot IK. Existing basic run clips are reused. No additional runtime dependency, environment-art production, live Blender edit or merge occurred. The later internal build 50 delivery is recorded separately below. Native and recorded Simulator results establish behaviour/readability, not physical touch/controller comfort, sustained iPhone performance or enjoyment. Private source-bound recordings, traces, checks and review evidence remain preserved outside Git.

### Readability follow-up — verified locally, review requested

[PR #267](https://github.com/RonildoBraga/lauder/pull/267), frozen application/test/tooling source **a4954e3937876010814f9d46f8011740add6924b**, addresses all three findings in [#266](https://github.com/RonildoBraga/lauder/issues/266). The complete standard check passes. The compact HUD dismisses introductory help after accepted gameplay input, keeps source switching available and retains full help in Pause. Outcome actions have explicit light text. Dim opaque cellar footprint strips derive from the shared layout without restoring slabs/collision; conservative projected-body protection hides overlapping strips immediately and restores them only after clearance. Native tests cover actual moving rendered bounds and viewport-aspect consistency.

All five fresh recordings pass: journey 9/9 (105.3 s, 6,213 frames; cues 14/14), defence 3/3 (9.8 s; cues 2/2), recovery 4/4 (2.7 s), Focus 5/5 (25.2 s; cues 8/8), Sprint 5/5 (6.8 s). The journey finishes at health 100 after real combat, all floors, healing and the shortcut. [Requested comparison captures and exact verification limits](reviews/outdoor-readability/README.md) are committed for Claude's recheck. Source-bound full check/recording evidence remains private. [Check256](https://github.com/RonildoBraga/lauder/actions/runs/46206344087) passes on documentation head79b0dd6, whose app/tests/tooling match the frozen source. Independent final source review found no blocker; Claude’s final non-blocking recheck remains requested. Posting that request does not establish his approval.

### Internal TestFlight build 50 — available

The maintainer explicitly requested “Can you deliver to my phone using TestFlight” (project chat, 29 November 2026; no public permalink). [PR #268](https://github.com/RonildoBraga/lauder/pull/268) freezes source **c2ba0bbd3447bf01e31a1e21e2175a42209b05db** on the clean named `codex/outdoor-testflight` branch. Its only difference from reviewed readability head79b0dd6 is the discovered unused build number **49 → 50** in Debug/Release; version remains **0.1.0**. The reviewed-preview workflow preserves main and the unmerged stack.

Fresh Apple discovery used Lauder's own bundle ID and checked accepted/processing reservations before selecting 50. The archive command refreshed reservations, reran the complete standard check and bound its receipt/log digest to the frozen source. [Check257](https://github.com/RonildoBraga/lauder/actions/runs/46206793396) passes on that exact source. Hosted and independent source reviews found no release blocker. Claude’s core review is complete; his final recheck of the three addressed non-blocking readability findings remains requested in #266.

All five gameplay recordings remain bound to unchanged application/test/tooling sourcea4954e3, with exact results above. An additional build 50 recovery recording passes 4/4 (2.6 s, 141 frames), including Pause/release/resume/Restart. An inspected video frame visibly confirms **Lauder 0.1.0 (50)** in Pause. Normal interactive Simulator was reopened after the recording.

Independent pre/post-upload audits pass **189/357 assertions**: source/check/archive fingerprints, strict signature/profile authority and expiry, matching dSYM, fixed internal-only export policy, three intended WAVs and the source/export-manifest-matching mannequin JSON (17 bones/13 clips), and no historical models/authoring content or DEBUG runner/camera overrides in Release. The original armature, authored derivative and export-tool hashes remain consistent with provenance.

The single API-authenticated upload finished **COMPLETE** with **zero upload errors**. Apple readback at **00:52:12 UTC on 29 November 2026** confirms **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING**, and available to the existing intended internal testers. Actual app/build/version and group/build/tester joins pass; the group and tester sets are unchanged. Exact **en-AU** notes and the localization's actual related build are verified at **00:52:20 UTC**. No tester invitation, public review, pricing/availability change, app uninstall or merge occurred. Source, archive, symbols, API receipts, audit reports and recordings remain preserved privately.

This later documentation record changes no app, tests, tooling or resources from the frozen delivery source. Open **TestFlight → Lauder → Update**. Try sprinting, the outdoor routes, the upper room, cellar cutaways and the service shortcut. Touch uses **Run/Walk**; PS5/Xbox uses **L3 / left-stick click**. Physical controls, sustained iPhone performance and whether exploration/combat are enjoyable remain unverified until human feedback.

## Dungeon readability and internal delivery — verified preview

The maintainer requested the reviewed dungeon through TestFlight and resolution/closure of open GitHub issues before further feedback (chat, 29 November 2026). Claude's [actual review of a3e95f1](https://github.com/RonildoBraga/lauder/pull/255#issuecomment-7245831901) independently passes all four routes and reports no blocker, while filing two readability findings. This follow-up preserves the unmerged stack and main.

- [#258](https://github.com/RonildoBraga/lauder/issues/258): retain conservative reachable triangles from each accepted wind-up envelope. Every drawn triangle and its connector hull are checked against shared floors and circular wall clearance. Cache the mesh until the accepted action/topology changes; do not move contact authority into presentation. A truly unreachable envelope may remain empty.
- [#259](https://github.com/RonildoBraga/lauder/issues/259): near corners, resolve a shorter focused side goal through existing collision instead of discarding both wall-blocked full-width slots. Preserve the original approach deadline, side resets, attack commitments, speeds and resource rules. No persistent-orbit or outline framework is added.
- Restore the existing AppVersion label in Pause so TestFlight testers can identify their installed build.

Both retained overlap traces are valid: one recorded Focus run is approximately 1.7%, while Claude's independent same-source run reproduces approximately 47%. Five portable frame schedules expose that sensitivity; the corrected slot geometry reduces their maximum to approximately 2.3%, with all seven-hit counters winning at health 100. These are scripted readability checks, not universal guarantees for arbitrary movement or phone enjoyment.

[PR #260](https://github.com/RonildoBraga/lauder/pull/260), application/test/tooling source **5626130a529054f5e10209f9f261f567ad7f9c3d**, passes the complete local check and [Check242](https://github.com/RonildoBraga/lauder/actions/runs/46198605664). Independent source review and hosted Codex review found no blocker. The runner now counts observed/visible wind-ups and fails a regression route if coverage differs; it also records actual visibility/triangle metadata. A native renderer test counts indexed triangles because RealityKit deduplicates vertices, and rechecks the actual emitted geometry's safety certificate.

All four fresh recordings on that source pass:

| Route | Result | Actual evidence |
| --- | --- | --- |
| dungeon-focus | 5/5, 23.0 s, 1,332 frames | Seven hits/six blocks, health 100; wind-up cues 6/6; overlap 2.23% of 988 active/living frames (2.30% focused-only) |
| dungeon-journey | 7/7, 69.4 s, 4,078 frames | Fourteen hits/eleven blocks, real healing, both guards, shortcut return and exit; cues 14/14; final health 100 |
| dungeon-defence | 3/3, 10.1 s, 577 frames | One block/one evasion, health 100; cues 2/2 |
| dungeon-recovery | 4/4, 2.7 s, 139 frames | Pause/release/resume/full Restart; no enemies/cues 0/0 |

Actual sweep/thrust preparation captures show the amber subset stopping at walls/floor edges. Captures are asynchronous, so named marks do not guarantee every screenshot remains in its original phase. The pose/warning clock, actual renderer geometry, cache reuse and cleanup are covered separately by native tests. Pure optimized warning generation measured 0.13–6.49 ms on this Mac, excluding RealityKit mesh creation; recorded Focus simulation mean 1.32 ms/max 75.8 ms includes first-use work. This is Simulator evidence, not phone performance. A separate build 49 recovery recording passes and its video frame visibly confirms **Lauder 0.1.0 (49)** in Pause.

The [issue triage](reviews/dungeon-preview-issue-triage.md) records completed/superseded/not-planned distinctions. The maintainer requested closure before human feedback, so closing technical slices does not assert that every proposal was implemented or that physical acceptance occurred.

### Internal TestFlight build 49 — available

The maintainer explicitly authorised this internal delivery. [PR #261](https://github.com/RonildoBraga/lauder/pull/261) freezes source **84747be20df6dfc85c049dbbaf2fab4ca8f6b8fc**, whose only change from the verified correction source is the discovered unused build number 48→49. Version remains **0.1.0**. The clean named release branch uses the reviewed-preview workflow; no main/stack merge is inferred.

Apple discovery checked Lauder's own bundle ID and accepted/processing reservations before selecting 49, and the workflow refreshed reservations before archive/upload. The archive reran the complete standard check and bound its receipt to the exact source. [Check243](https://github.com/RonildoBraga/lauder/actions/runs/46198692764) passes on the frozen release head; hosted source reviews have no findings.

Independent pre/post audits pass **184/345 assertions**: source/check/archive fingerprints, signature and profile authority/expiry, matching app/dSYM UUIDs, fixed internal-only export settings, exactly three WAVs and the source/export-manifest-matching mannequin JSON (17 bones/13 clips), and no historical USDZ/authoring content or DEBUG runner/overrides in Release.

The single API-authenticated upload finished **COMPLETE** with **zero upload errors**. Fresh Apple readback at **23:05:24 UTC on 28 November 2026** confirms the build **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING**, and available to the existing intended testers. Actual group/build/tester joins pass; group and tester membership are unchanged. Exact **en-AU** testing notes and the localization's actual related build are verified at **23:05:31 UTC**. No tester invitation, public App Store submission, pricing/availability change or app uninstall occurred. Signed archives, symbols, receipts, API readbacks, audit reports and recordings remain private and preserved.

Choose **TestFlight → Lauder → Update**. Availability is verified; physical installation, touch/controller comfort, sustained phone performance and enjoyment remain for human feedback. Main, bridge checkpoints and the unmerged stack are preserved.

## Basic-rig dungeon — review and playtest pending

**Historical base implementation:** this section preserves the original #255 verification. Claude's later review is complete and its two readability findings are addressed above. Build 49 is now available; human playtest remains pending.

The maintainer assigned the combined mannequin/dungeon experiment after reporting that the isolated duel lacked Soulslike combat feel and Eitr-style corridors. [Issue #243](https://github.com/RonildoBraga/lauder/issues/243) owns progress; [ADR 0023](decisions/0023-basic-rig-dungeon-prototype.md) records the selected simple 17-bone armature, route and reset semantics. The external character mesh and detailed hands are excluded. The anonymous mannequin does not replace the preserved story characters.

The route has a safe entry, bent approach, two sequential sentry rooms, a once-per-life recovery find, a far-side shortcut and an exit. Room kills leave exploration running. Health/stamina carry between rooms. Death Retry restores encounters/recovery while retaining an opened shortcut; Pause Restart resets the whole route. The shortcut provides a return/navigation loop; sequential encounters still both reset after death, so it does not bypass the first required fight. Focus is restricted to an active opponent with clear sight. Shared layout values supply terrain and triggers; Blender-authored body poses follow simulation-owned movement/action timing.

Implementation is prepared in [PR #255](https://github.com/RonildoBraga/lauder/pull/255), stacked on #242. **Verified application/test/tooling source: 577d110b1cf37040c843cd4d94a8df4d2b719dc5.** The complete `./scripts/check` passes, including formatting, native build/Swift Testing and all four native command routes. Independent source reviews checked rules, presentation, integration and documentation; the slow-call trigger finding is fixed with regressions that fail against the old wrapper. Claude's concrete phase-marker finding [#253](https://github.com/RonildoBraga/lauder/issues/253) is addressed; the subsequent [base-dungeon review](https://github.com/RonildoBraga/lauder/pull/255#issuecomment-7245831901) independently verifies that fix.

All four fresh rendered Simulator runs pass on that source, with no failures, at the unchanged orthographic 35°/45° framing:

| Route | Result | Actual evidence |
| --- | --- | --- |
| dungeon-focus | 5/5, 25.4 s, 1,486 frames | Active-enemy Focus, backpedal/strafe, seven hits/eight blocks, room clear releases Focus and exploration continues |
| dungeon-journey | 7/7, 72.1 s, 4,261 frames | Both encounters, fourteen hits/fourteen blocks, a real injury healed, opened shortcut/return and actual exit; final health 100, zero Retry |
| dungeon-defence | 3/3, 10.1 s, 581 frames | Directional block and real timed evasion, health 100 |
| dungeon-recovery | 4/4, 2.7 s, 139 frames | Paused actions ignored, release/resume, fresh movement and one native full Restart |

Captured first/second-room, recovery and route frames were inspected. Foreground doorframes and adjacent returns no longer hide the captured hero's feet/body; collision footprints are unchanged. The complete journey follows real command input without injected positions, health or progress. The driver now returns to local Focus range and uses actual doorways rather than requesting paths through corners.

The original 17-bone source is byte-preserved; portable pose checks cover 13 clips/351 samples, a separate 240 Hz Blender audit covers 2,713 poses, and a scratch re-export of the final source produces byte-identical JSON. Native tests cover phase remapping, fixed-size weapon tips, natural arm reach, moving guard, recoil, direction-neutral dodge, visual floor correction and reset. The [source README](../blender/animations/mannequin/README.md) records reproduction and numerical limits. No open Blender scene was edited.

**Limits at that source:** every recorded attack envelope was omitted by the conservative scenery-clearance rule; body/weapon poses were the primary cues. The #258 correction above restores reachable warnings. Hands remain rigid, clip changes have no blend and Guard is a held brace rather than a distinct impact clip. Combat balance is unchanged; [#245](https://github.com/RonildoBraga/lauder/issues/245), [#246](https://github.com/RonildoBraga/lauder/issues/246) and broader flask/groups/rest suggestions are closed as not planned for this preview. The navigation shortcut does not bypass a mandatory encounter after death.

Simulator p99 frame intervals are approximately 31.8–32.7 ms on the three longer routes and 187.5 ms on the short recovery route, including startup/scheduling spikes. These are not phone performance or enjoyment evidence. Recordings, traces, screenshots, check receipts and source fingerprints remain outside Git. Human playtest/physical acceptance, external feedback and merge remain open.

At that checkpoint, TestFlight still held the earlier flat-duel **0.1.0 (48)**. Its release and earlier camera/duel results below retain their exact sources; build 49 above records the subsequent dungeon delivery.

## Duel readability follow-up — in progress

[PR #242](https://github.com/RonildoBraga/lauder/pull/242), tracked by [issue #241](https://github.com/RonildoBraga/lauder/issues/241), implements the maintainer-assigned subset of the [review triage](https://github.com/RonildoBraga/lauder/issues/240): compare parallel projection, reduce projected fighter overlap, make committed enemy preparation clearer and let a free slash follow movement aim. Work starts from decision/documentation checkpoint **16a202e6d4c97eef115701d2f3719f4ea9a4bc00**; the source-bound 83b79e7 comparison and build47 delivery below remain historical evidence. Their successful checks do not validate this changed source.

**Historical delivery status:** internal TestFlight **0.1.0 (48)** delivered this flat-duel revision. The technical slice of #241 is now closed; the later negative gameplay feedback led to the dungeon above. Human phone evaluation and merge are not established by this historical delivery.

### Working preview

- **Camera:** preserve the selected 35° downward pitch, 45° yaw, smooth hero/focused-pair following and approximately 10.1% centred 1.85 m actor height. Orthographic is the working preview after rendered comparison, including its Release configuration, with an approximately **14.998 m full vertical world span** at 35°. Debug can compare that with the preceding 24° vertical-FOV perspective view through `--camera-projection perspective|orthographic`; the 30.5°/35°/40° pitch comparisons remain available. Projection selection changes no combat or input rule. This preview choice awaits human evaluation on the phone.
- **Enemy approach:** try a short screen-lateral approach near attack range with a latched side, preferring a collision-clear route. A blocked route or a 1.25 s attempt limit restores direct engagement rather than indefinite circling. Existing fighter separation, swept scenery collision, leash, acceptance conditions and sweep/thrust timings remain.
- **Preparation cues:** cache a broad sweep mesh and narrow thrust mesh with subtle amber fill/outline. Their origin and orientation come from the accepted action; they do not independently follow the hero. Profile reach and half-angle include the same target-disc range/angular margin as contact. A 0.6 m centre cutout preserves feet/focus-ring visibility inside ordinary body separation. These are full-action warning envelopes, not exact hit maps: active timing, movement and scenery remain authoritative. Hide them during active/recovery, Pause/interruption, reset and outcome; resume presents only the current wind-up.
- **Free-slash aim:** valid movement at the fresh press supplies an unfocused slash's requested direction, including a late buffered request. With no valid movement, retain current facing. Snap the visible facing only when accepting the slash, then preserve its committed direction. Focused slashes retain the existing bounded facing at acceptance. Guard, dodge, stamina, buffer lifetime and shared input priority remain unchanged.

No extra enemy, art asset, target selector, orbit/zoom control, new input stick or combat authority is introduced. The [walkthrough](gameplay-script.md) describes the encounter and [architecture](architecture.md) identifies the owners.

### Verification and review

**Verified application/test/tooling source:** 0e57b6d6ca4e4e7afa098ea6405e953cc43b0dd5. The complete `./scripts/check` passed on 28 November 2026. Native tests cover action-direction and bounded-approach regressions; parallel projection/rays and actual renderer agreement; warning reach, angle, orientation, geometry reuse and phase cleanup; and world-level Pause/resume/Retry cleanup. Independent source reviews found no blocking issue in the core AI/aim or camera/stage/world integration.

Six recorded Simulator runs on that source pass, all at 35° and health 100 with no failures. The orthographic runs use the default without a projection override; perspective is the Debug comparison.

| Projection | Route | Result | Actual evidence |
| --- | --- | --- | --- |
| Orthographic | duel-attack | 2/2, 18.9 s, 1,106 frames | Victory, seven sword contacts, six blocks, no Retry |
| Orthographic | duel-defence | 2/2, 4.7 s, 261 frames | One block and one timed evasion |
| Orthographic | duel-recovery | 4/4, 2.7 s, 138 frames | Pause/release/resume, fresh movement, one native Restart |
| Orthographic | duel-focus | 5/5, 21.6 s, 1,256 frames | Boundary retreat/strafe, seven contacts/seven blocks, victory, focus released |
| Perspective | duel-defence | 2/2, 4.6 s, 262 frames | One block and one timed evasion |
| Perspective | duel-focus | 5/5, 21.5 s, 1,254 frames | Boundary retreat/strafe, seven contacts/seven blocks, victory, focus released |

Summaries report actual projection, pitch/offset and the orthographic span, approximately 14.998 m, which is absent for perspective. Both warning kinds were observed on the attack, defence and focus runs; native stage/world tests establish active/recovery disappearance and interruption/reset cleanup. Matched sweep-preparation and orthographic boundary captures were inspected: parallel lines, consistent depth scale, feet, ring, weapons, warnings and HUD remain clear. Orthographic at 35° is the working preview for TestFlight evaluation, not claimed maintainer acceptance. Separate asynchronous captures show comparable phases, not identical poses. Recordings, screenshots, traces, summaries and the check receipt remain outside Git.

Core tests cover free-stick flicks and buffered aim; there is no dedicated rendered gesture or physical-control proof for those cases. Simulator p99 frame intervals are approximately 33.2–33.3 ms on five routes and 144.3 ms on the short recovery route, including startup/scheduling. This is not phone performance, touch/controller comfort or enjoyment evidence.

Delivery source **aa1cb30d25fa2078424136b4d3886abd91f5dc1a** has identical application/test/tooling content to 0e57b6d; the later change records documentation. [Check 238](https://github.com/RonildoBraga/lauder/actions/runs/46129594495) passed on that exact delivery source, and independent source/documentation review found no blocking issue. Hosted Codex app review completed without findings on 0e57b6d; PR #242 comments and review threads had no outstanding findings in the pre-upload check. Claude has been asked, with no response claimed. Earlier reviews and checks below remain tied to their recorded sources.

### Internal TestFlight build 48 — available

The maintainer explicitly authorised TestFlight delivery for this follow-up. Internal **0.1.0 (48)** is available from frozen reviewed source **aa1cb30d25fa2078424136b4d3886abd91f5dc1a**, using the [reviewed-preview release workflow](../CONTRIBUTING.md#reproducible-release-command) on the clean named branch before merge. Apple discovery checked accepted/processing uploads and confirmed the number was unused before archive/upload.

The archive workflow reran the complete standard check and bound its receipt to the frozen source. Bundle/version/build/team, signature/provisioning, matching dSYM, unchanged archive fingerprint and internal-only export policy passed verification. Independent pre-upload and post-upload audits passed.

The single API-authenticated upload finished **COMPLETE** with **zero upload errors**. Apple readback at **09:33:19 UTC on 28 November 2026** confirmed the build **VALID**, unexpired, **INTERNAL_ONLY**, **IN_BETA_TESTING** and available to the existing intended internal groups. Group/build/tester joins passed, with unchanged group and tester membership. Exact **en-AU** testing notes and their actual related-build readback were verified. Private archive, symbols, receipts and audit evidence remain outside Git.

Choose **TestFlight → Lauder → Update** to evaluate camera readability, side approaches, warnings, free-slash aiming, defence, Pause and Retry. Tester availability is verified; physical installation, controls, phone performance and enjoyment are not. No app was uninstalled, no tester invited and no public App Store submission or change to public pricing/availability was made. Build47 remains the earlier duel comparison; merge and Claude/human feedback remain separate.

## Camera and enemy-focus follow-up — in progress

**Earlier source record:** this section preserves the focus and three-angle perspective work through checkpoint 16a202e. The readability follow-up above owns historical duel changes and build 48 delivery status; #243 above owns current work.

The maintainer requested a camera closer to Eitr's framing and a way to retreat without turning away from the enemy (chat, 28 November 2026; no public permalink). [Issue #238](https://github.com/RonildoBraga/lauder/issues/238) tracks this follow-up in [PR #239](https://github.com/RonildoBraga/lauder/pull/239), stacked on [PR #237](https://github.com/RonildoBraga/lauder/pull/237).

The view uses a fixed 45° diagonal orientation and a 24° vertical perspective field of view. The maintainer selected a 35° downward pitch (option B) after reviewing the three Simulator views below. These are our 3D adaptation informed by Eitr footage, not measured Eitr camera parameters. Translation follows the hero when free and the fighters' midpoint when focused, with smooth frame-rate-independent damping. The camera never orbits with movement or focus; Retry snaps it to the fresh composition. Rendered geometry and screen projection share that transform.

Focus is an explicit toggle, with bounded facing towards the one living opponent and a ground-ring indicator. It works while idle, moving or guarding, but cannot redirect or cancel an accepted slash or dodge. Focus persists through Pause and input interruption; Retry or either fighter's defeat clears it. Paused/suppressed commands are consumed rather than replayed.

### Camera-pitch comparison — verified in Simulator

**Selection:** after the side-by-side captures and the recommendation of option B, the maintainer said **“Let’s proceed with your recommendations”** (chat, 28 November 2026; no public permalink). This selects the implemented 35° perspective framing, retaining 45° yaw, 24° vertical FOV, following and Focus. The alternate Debug views remain useful verification controls. Selection is not a phone playtest, merge instruction or TestFlight upload.

The maintainer approved comparing 30.5°, 35° and 40° downward tilt, with 35° as the candidate default (chat, 28 November 2026; no public permalink). This continues the existing PR and issue; it does not authorise merge or TestFlight delivery. Yaw, lens, follow/focus behaviour, input and combat remain shared.

| Downward pitch | Camera offset (x, y, z), metres | Status |
| --- | --- | --- |
| 30.5° | (22.659590, 18.876242, 22.659590) | Debug comparison |
| 35° | (20.489737, 20.289818, 20.489737) | Selected/default |
| 40° | (17.929450, 21.276270, 17.929450) | Debug comparison |

The three offsets are calibrated for the same centred 1.85 m actor height, approximately 10.1041% of viewport height at 24° vertical FOV. All three are pulled back from the preceding revision's approximately 12.7254% actor height, making the actor about 20.6% smaller on screen to retain full opposite-corner feet at 40°. The new 30.5° option is recalibrated too; it is not the unchanged earlier framing. Equal centred scale does not imply identical perspective at every world position.

The existing [play and playtest scripts](../CONTRIBUTING.md#scripted-simulator-playtests) accept only `--camera-pitch 30.5`, `35` or `40`, forwarding a Debug-only launch argument. Release uses only the selected 35° view. Recorded summaries include the actual pitch and offset. Comparisons reuse `duel-defence` and `duel-focus` and show corresponding marked encounter phases with timestamps, rather than claiming identical poses across asynchronously captured runs. No extra scene, pose injection, gameplay control, orbit or zoom system is introduced.

**Verified source:** 83b79e78994052b95089e6ac555654dcf4d3f22d. The complete `./scripts/check` passed at 08:08:38 UTC on 28 November 2026, including formatting/build, hosted Swift Testing with all four native routes and the portable contracts. Projection tests verify the three actual pitches, common centred character scale, diagonal orientation and both fighters' head/feet at near and opposite corners without relaxing the viewport bounds. Independent Codex review found no actionable issue in the camera selection, launch arguments, release isolation, metadata or tests.

Eight recorded runs on that same built Debug app passed. The four 35° runs used the ordinary default with no camera override; the remaining runs verify both alternate launch selections. Every run ended with health 100 and no failures. Only the recovery route intentionally uses Retry.

| Pitch | Route | Result | Actual evidence |
| --- | --- | --- | --- |
| 35° | duel-attack | 2/2, 18.6 s, 1,096 frames | Victory, seven sword contacts, six blocks |
| 35° | duel-defence | 2/2, 4.6 s, 255 frames | One block and one timed evasion |
| 35° | duel-recovery | 4/4, 2.7 s, 140 frames | Pause/release/resume, fresh movement, one native Restart |
| 35° | duel-focus | 5/5, 21.3 s, 1,230 frames | Boundary retreat/strafe, victory, seven contacts/seven blocks, focus released |
| 30.5° | duel-defence | 2/2, 4.5 s, 255 frames | One block and one timed evasion |
| 30.5° | duel-focus | 5/5, 20.4 s, 1,185 frames | Boundary retreat/strafe, victory, seven contacts/six blocks, focus released |
| 40° | duel-defence | 2/2, 4.6 s, 256 frames | One block and one timed evasion |
| 40° | duel-focus | 5/5, 21.4 s, 1,242 frames | Boundary retreat/strafe, victory, seven contacts/seven blocks, focus released |

The app-reported pitch/offset in every summary agrees with its requested view. Actual sweep-preparation and boundary-retreat captures were inspected at all three pitches: feet, weapons, shield, focus ring and HUD remain visible. The 35° view shows more ground and fighter separation than 30.5° while retaining a less overhead presentation than 40°. Captures, recordings, traces and a source-bound manifest remain in the ignored local comparison folder. These are comparable encounter phases, not identical poses; timing figures are Simulator observations, not phone performance evidence.

Hosted [Check235](https://github.com/RonildoBraga/lauder/actions/runs/46124844322) passed on head 77a5863c83e10c36267e652f1daf29a70e3f8a8d, whose application/test/tooling source remains 83b79e7. Claude's [review](https://github.com/RonildoBraga/lauder/pull/239#issuecomment-7236453857) reports no blocking findings on earlier source 222ffed; the later calibration review is still requested. The visual framing choice is settled from Simulator captures. Physical controls, phone readability/performance and human gameplay acceptance remain open; build47 is unchanged. Current PR checks are separate from this source-bound CI record.

### Review follow-ups

At checkpoint 16a202e, Claude’s review identified perspective convergence and occasional projected body overlap as remaining differences/readability risks. Matched scale at that revision was approximately 10.1%; the review’s earlier scale comparison predates its calibration. The 35° view improved separation without guaranteeing that one fighter could never obscure the other.

Orthographic/longer-lens comparisons, side-approach enemy movement, attack-area indicators and stick-directed free slashes were triaged as separate proposals through [issue #240](https://github.com/RonildoBraga/lauder/issues/240), outside that framing selection. The authorised subset is now implemented for validation in #241 above. At the earlier revision, free slashes still used bounded current facing; those historical results do not describe the new movement-directed request.

### Initial focus implementation — verified on earlier source

**Verified source:** 6c765af17a8372c70bb4a18b7b18887b1644336a. The complete `./scripts/check` passed at 07:23:40 UTC on 28 November 2026, including formatting/build, hosted Swift Testing with all four native routes, and the declaration/export/release/recording contracts. New regressions cover focused backpedal/strafe/guard, bounded turns, committed action directions, buffered attack facing, once-only sub-tick focus, Pause cancellation, source generations and Retry/defeat release. Input tests cover all three sources, rapid touch taps, separate finger release and non-overlapping touch targets.

Fresh rendered Simulator runs on that exact application/test/tooling source pass:

| Route | Result | Actual evidence |
| --- | --- | --- |
| duel-attack | 2/2, 17.8 s, 1,048 frames | Victory, seven sword contacts, six blocks, health 100, no Retry/failures |
| duel-defence | 2/2, 4.6 s, 253 frames | One directional block and one timed evasion, health 100 |
| duel-recovery | 4/4, 2.7 s, 138 frames | Paused input consumed, neutral resume, fresh movement and native Restart |
| duel-focus | 5/5, 18.8 s, 1,082 frames | Focus, boundary retreat and strafe while facing the enemy; seven sword contacts/five blocks, victory, health 100, automatic focus release |

Before/after captures, videos, traces and summaries remain in the ignored local verification folders. Actual frames were inspected for diagonal scenery, upright fighters, focus ring, weapons, HUD and near-wall foot visibility. This exposed foreground walls hiding feet; the two foreground wall visuals now use 0.18m curbs while the flat collision boxes remain unchanged. Independent Codex source review found no blocking issue; its pending-focus/Pause and first-fixed-tick acquisition coverage suggestions were addressed. At that checkpoint, Claude/external review and human framing acceptance remained open; the later choice and review record above supersede that status.

At this checkpoint, no new TestFlight upload had been made: build47 remained the delivered earlier revision. Scripted raw commands and native touch tests do not establish physical R3/Tab delivery, real multi-touch comfort, sustained phone performance or enjoyment. Existing source-bound results below retain their original revisions; the #241 entry above owns subsequent delivery status.

## Internal TestFlight build 47 — available

**Verified delivery:** the maintainer requested delivery to the phone through TestFlight (chat, 28 November 2026; no public permalink), tracked in [issue #236](https://github.com/RonildoBraga/lauder/issues/236). Internal **0.1.0 (47)** is available to the existing Lauder testers from frozen reviewed source **e984b60446152716a1b3d1add7b2122b593a7f67**, on the clean named branch codex/graybox-duel. This uses the documented reviewed-preview path without merging [PR #235](https://github.com/RonildoBraga/lauder/pull/235) or [PR #237](https://github.com/RonildoBraga/lauder/pull/237).

The preview contains the single-hero duel, shared touch/controller/keyboard input and the corrected held-Guard/Dodge-buffer handoff. New positive, suppression and interruption regressions pass: the old branch fails eight assertions; corrected code passes all 26 combat test functions. Independent exact-tree review and the [fresh automatic review](https://github.com/RonildoBraga/lauder/pull/237#issuecomment-7235410783) report no findings. The reported P2 thread is resolved; Claude's separate requested review is not claimed complete.

Fresh source-bound ./scripts/check passed at **06:33:56 UTC on 28 November 2026**, including formatting/build, hosted Swift Testing, all three native command routes and resource/export/release/recording contracts. [CI231](https://github.com/RonildoBraga/lauder/actions/runs/46117051629) passed on that same source. Fresh rendered routes pass: duel-attack 2/2 (seven contacts, seven blocks, health 100, no Retry); duel-defence 2/2 (one block and one real timed evasion, health 100); duel-recovery 4/4 (Pause/release/resume/native Restart), all without failures. Simulator evidence does not establish phone performance or enjoyment.

Fresh Apple discovery selected unused build47 after checking accepted/processing reservations and captured the existing internal-group/tester baseline. The signed Release archive passes bundle/version/build/team signature and matching-dSYM verification. Independent pre-upload audit passes **66 assertions**; independent post-upload audit passes **111 assertions**, reconfirming source/check-log binding, unchanged full archive fingerprint, strict signature/provisioning/symbols, exactly the three intended WAVs, no retired models or DEBUG runner, and internal-only export policy.

The single API-authenticated upload returned exit0. Apple readback at **06:49:09 UTC** confirmed **COMPLETE**, **zero upload errors**, **VALID**, **unexpired**, **IN_BETA_TESTING**, **INTERNAL_ONLY**, and availability to all intended existing internal groups. Actual app/build/version and group/build/tester joins pass; a fresh raw internal-group snapshot also matches the original set. Exact **en-AU** testing notes and their actual related-build response were verified at **06:49:41 UTC**. Source remained frozen through upload and the independent post-upload audit; this later documentation record changes no app, tests, tooling or resources.

Choose **TestFlight → Lauder → Update**. Test attack readability, shield/dodge timing, stamina pressure, Pause/Retry and whether another attempt feels worthwhile. Physical installation, touch/controller comfort, audio, gameplay acceptance and sustained phone performance remain unverified. Private archive, symbols, logs, recordings and Apple receipts remain retained outside Git; no app was uninstalled, no tester invited and no public App Store submission made. Build46 remains the earlier bridge comparison. The issue stays open for human acceptance and a separately authorised merge.

## Assignment and scope

After the Eitr research and reuse audit, the maintainer said **“Proceed with your recommendations but don’t forget to open a git issue and track its progress”** (chat, 28 November 2026; no public permalink). This assigns the first small duel experiment. The [research](research/eitr-gameplay-and-reset-proposal.md) retains dated evidence and later proposals; [ADR 0022](decisions/0022-single-hero-graybox-duel.md) records the runtime change.

One anonymous hero, sword, held directional shield, dodge and stamina fight one enemy with a warned sweep and thrust in a flat primitive arena. No settled character/story replacement, progression, inventory, parry, charged attack, extra enemy roster or new artwork is included.

The active bridge/squad/shooting graph and its obsolete test requirements are retired. [Two named checkpoints](milestones/bridge-prototype.md) preserve merged main and the unmerged pilot separately. Authored Blender sources, reference exports, art, provenance, private delivery evidence and unrelated worktrees are retained. The [bridge verification history](bridge-prototype-plan.md) preserves the old source/build records. Existing TestFlight 0.1.0 (46) is still the bridge, not this duel.

## Input and interaction contract

| Action | Keyboard | PS5 / Xbox | Touch |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Movement stick |
| Attack | F | R1 / RB | Attack |
| Hold guard | Q | L1 / LB | Guard |
| Dodge | Space | Circle / B | Dodge |
| Focus / unfocus enemy | Tab | R3 / Right stick click | Focus / Unfocus |
| Pause / resume | Escape | Options / Menu | Pause / Resume |
| Menu confirm / outcome Retry | E | Cross / A | Dedicated menu/Retry target |

Movement is camera-relative. Without focus, Guard holds facing while the hero moves more slowly. Focus turns towards the enemy at a bounded rate while the hero can strafe, retreat or guard; release Guard to regain stamina. Accepted attacks and dodges commit their direction even if focus changes. Simultaneous command priority is **Pause → fresh Focus → Dodge → Guard → Attack**. A fresh Focus consumes simultaneous Attack/Dodge requests while preserving held Guard; suppressed fresh commands are consumed. A late-recovery request may buffer one next action for a short bounded handoff, not an entire combo.

Source/lifecycle changes clear captures and pending actions and require neutral input. Pause freezes actors and action timers. Focus selection survives both; Retry and defeat clear it. Captured touch controls remain mounted until every finger lifts, including centred-stick contact. Resume does not replay inputs pressed while paused. Foreground Lauder keeps the screen awake; leaving it restores normal idle locking.

## Starting tuning

Values are this prototype's experiments, not recovered Eitr constants.

- Hero health 100, enemy health 168, stamina 100.
- Slash: 24 damage/24 stamina; 0.19 s preparation, 0.16 s contact sweep, 0.32 s recovery.
- Enemy sweep: 40 damage, 22 blocked stamina; 0.65/0.22/0.9 s preparation/contact/recovery.
- Enemy thrust: 65 damage, 34 blocked stamina; 0.95/0.16/1.1 s.
- Dodge: 30 stamina; 0.03 s vulnerable start, 0.2 s protected movement, 0.24 s vulnerable recovery.
- Movement 2.8 m/s; held guard slows it to 40%. Unheld stamina recovery starts after a short cost-dependent delay.

The blade's shared pose controls the swept contact interval and thrust reach. Hits resolve once per action with range, facing and scenery checks. Normal successful contact causes damage; there is no compulsory weak-point chain. Stationary mashing is tested as a negative control, while a defensive route must be able to win. These controls do not establish overall balance or enjoyment.

## Verification status

**Initial implementation verification:** the following record retains its original source; the build47 entry above owns the newer reviewed/delivered revision. Frozen implementation source cad54500e61fcbdb805c758a6c5b970776b88de3 passes the complete ./scripts/check on 28 November 2026: formatting, iOS build and hosted Swift Testing, including all three native command routes. Portable checks include 18 declaration mutations, 54 Blender export tests, 31 offline release-contract tests, six recording-lifecycle tests and three sound fingerprints. The combat suite covers once-per-action contact, the shared blade interval, facing, resource exhaustion, buffer handoff, invulnerability and reset; its stationary attack-spam control loses while causing useful damage. Actual captured-touch Retry and sub-tick source-generation regressions pass.

Fresh rendered Simulator recordings on that same implementation source pass:

| Route | Result | Actual evidence |
| --- | --- | --- |
| duel-attack | 2/2, 18.8 s, 1,099 frames | Victory, seven real sword contacts, six blocks, health 100, zero Retry/failures |
| duel-defence | 2/2, 4.6 s, 255 frames | One directional block and one real timed evasion, health 100, zero failures |
| duel-recovery | 4/4, 2.7 s, 140 frames | Paused inputs ignored, released controls resume, fresh movement and one native menu Restart |

Screenshots/video/traces and summaries remain in the ignored verification folder. Captured frames were inspected for readable actors, weapons and HUD. Frame-time observations are Simulator evidence, including startup/scheduling spikes; no 60 fps phone claim follows.

Independent review findings were addressed: buffered-facing drift, handoff tolerance, visual/contact timing, orphaned helpers and historical links. Twenty-five moved reference files match the original source bytes/LFS hashes; no Blender source changed. Documentation file/heading links pass. [PR #237](https://github.com/RonildoBraga/lauder/pull/237), stacked on research PR #235, owns current CI/external-review status. The later evidence-only documentation commit changes no application/test/tooling files.

At this historical checkpoint, no new phone, TestFlight, enjoyment or measured phone-performance acceptance was claimed. The technical/delivery slice of #236 is now closed; later release records above preserve the actual deliveries separately from human acceptance and merge.

Historical checkpoint commands (use the README's dungeon routes on the current branch):

    ./scripts/check
    ./apple/scripts/playtest

The routes drive real shared input, not injected damage or outcomes. The original three cover a native win, block/timed evasion, and pause/release/resume/Restart. The fourth covers focus, boundary retreat and strafe through a real victory; source-bound results are above. Retained collision tests include previous wall-contact escape regressions as plain geometry fixtures.

## Next gate

The mission is available as internal TestFlight 0.1.0 (52), with exact-source CI/checks, source review, signing/audits, Apple processing, notes and existing-tester access verified above. The earlier positive feedback followed build 51 delivery and the mission handoff, but the tested build and device were not specified. Claude’s requested mission review and #266 readability recheck remain open; silence is not approval. Main and the preview stack stay unmerged. Physical mission comfort/performance and enjoyment remain separate from Simulator proof.

The next human session should compare the direct cellar route with the optional upstairs/rear route: is earning the shortcut worth the travel, does retaining it after death make Retry useful, and is the package clearly separate from medicine? Check sprint, stairs/cutaways, threat readability and the return objective on the phone. Keep further buildings, art, streaming, parries and additional combat systems behind feedback on this bounded mission.
