# Dungeon preview issue triage

**Recorded:** 29 November 2026. **Agent:** Codex, implementer and release reviewer.

The maintainer requested the latest dungeon TestFlight preview and resolution/closure of outstanding issues before further feedback. This record distinguishes completed technical work, current fixes and proposals **not planned for this preview**. Deferring a proposal does not implement it, reject it permanently or claim a maintainer-approved product decision.

## Evidence and boundaries

[PR #255](https://github.com/RonildoBraga/lauder/pull/255) at `a3e95f112346510623dbabb34bb2f99f99bb2cc9` contains the verified dungeon implementation. [Claude's review](https://github.com/RonildoBraga/lauder/pull/255#issuecomment-7245831901) independently exercised all four routes and reported no blocker to that step, while raising #258/#259. The [prototype plan](../prototype-plan.md) preserves exact checks, source identities and limitations. Its previous flat-duel build 48 delivery is historical evidence, not delivery of the dungeon.

The table records **all 22 issues observed open in the GitHub readback at 22:38 UTC on 28 November 2026**. Its dispositions are intended outcomes; they do not claim that closure, new verification or Apple processing has already happened. GitHub comments and subsequent release records establish those events.

| Issue | Observed | Disposition and retained scope |
| --- | --- | --- |
| [#225](https://github.com/RonildoBraga/lauder/issues/225) Two-leader party | Open | Close as superseded by the single-hero direction. Preserve the unmerged [PR #228](https://github.com/RonildoBraga/lauder/pull/228) and its [checkpoint](../milestones/bridge-prototype.md); do not merge or erase the pilot. |
| [#234](https://github.com/RonildoBraga/lauder/issues/234) Eitr research/reset | Open | Complete the research and preservation slice. The [study and roadmap](../research/eitr-gameplay-and-reset-proposal.md) remain references, not an assignment to implement every phase. |
| [#236](https://github.com/RonildoBraga/lauder/issues/236) First duel | Open | Complete the implemented, checked and delivered technical slice. Preserve build 47 evidence and unresolved human gameplay/physical acceptance limits. |
| [#238](https://github.com/RonildoBraga/lauder/issues/238) Camera and Focus | Open | Complete the camera/focus implementation and recorded comparison slice. Preserve the selected 35° framing and earlier source-bound results. |
| [#240](https://github.com/RonildoBraga/lauder/issues/240) Review index | Open | Archive the index only after each child's disposition is recorded. Closing it does not mean every recommendation was built. |
| [#241](https://github.com/RonildoBraga/lauder/issues/241) Duel readability | Open | Complete the technical/build 48 delivery slice; retain the later negative gameplay feedback and separate dungeon changes. |
| [#243](https://github.com/RonildoBraga/lauder/issues/243) Basic-rig dungeon | Open | Release pending. Close its technical/delivery slice only after the final fixes, exact-source checks/review, Apple processing and existing-tester access are verified. Human playtest remains separate. |
| [#244](https://github.com/RonildoBraga/lauder/issues/244) Fast Swift package | Open | Not planned for this preview. Keep the existing full check and one app module; a fast package and play-style test expansion remain future options. |
| [#245](https://github.com/RonildoBraga/lauder/issues/245) Retreat/Guard/attack behaviour | Open | Not planned for this preview. Tracking wind-ups, lunges, sustainable Guard, attack-choice changes and sprint are not delivered by the spacing fix. |
| [#246](https://github.com/RonildoBraga/lauder/issues/246) Hit weight | Open | Not planned for this preview. Existing visual recoil does not implement gameplay stagger, push, contact freeze, camera feedback, haptics or the proposed damage rebalance. |
| [#247](https://github.com/RonildoBraga/lauder/issues/247) Mannequin animation | Open | Narrower slice implemented in #243: preserved 17-bone rig, rigid proxies, separate props and 13 phase-driven clips. Clip blending, extra death/stagger/block-impact clips and broader reaction rules are not planned here. See the [rig contract](../../blender/animations/mannequin/README.md). |
| [#248](https://github.com/RonildoBraga/lauder/issues/248) Connected dungeon | Open | Narrower slice implemented in #243: connected flat route, sequential guards, useful single-use heal, persistent return shortcut and exit. Blender layout export, rest/flask loop, simultaneous groups, attack tokens and additional enemy kinds are not planned here. |
| [#249](https://github.com/RonildoBraga/lauder/issues/249) In-app tuning | Open | Not planned for this preview. No production tuning UI, persisted presets or phone camera/settings comparison is claimed. |
| [#250](https://github.com/RonildoBraga/lauder/issues/250) Shareable fight replay | Open | Not planned for this preview. Existing private scripted traces are not a player-facing recorder, share sheet or cross-build replay contract. |
| [#251](https://github.com/RonildoBraga/lauder/issues/251) Mac controller spike | Open | Not planned for this preview. Simulator iteration remains; no Mac controller forwarding or new target eligibility is claimed. |
| [#252](https://github.com/RonildoBraga/lauder/issues/252) Historical cleanup | Open | Not planned for this preview; cleanup not executed. The inventory is useful but needs fresh classification before any removal. Preserve unique evidence and valuable unmerged/authoring work. |
| [#253](https://github.com/RonildoBraga/lauder/issues/253) Phase-marker playback | Open | Complete the technical fix in #255: phase/progress remapping, named reaction durations and boundary/retiming tests, independently verified by Claude. This is not a merge claim. |
| [#254](https://github.com/RonildoBraga/lauder/issues/254) Layout ADR and flask | Open | Partial resolution: [ADR 0023](../decisions/0023-basic-rig-dungeon-prototype.md) records the Swift-layout departure. The flask/rest input, enemy groups and further layout authoring are not planned for this preview. |
| [#256](https://github.com/RonildoBraga/lauder/issues/256) Measured Eitr footage | Open | Complete as a research record, retaining Claude's measurements, build differences and stated unknowns. The measurements do not automatically adopt new tuning or mechanics. |
| [#257](https://github.com/RonildoBraga/lauder/issues/257) Camera follow/size/ring | Open | Not planned for this preview. Retain the selected 35° orthographic view, current actor scale and follow/focus behaviour; no new camera experiment is claimed. |
| [#258](https://github.com/RonildoBraga/lauder/issues/258) Missing dungeon warnings | Open | In progress: retain reachable warning geometry instead of dropping the entire envelope. Complete only after wall/floor truthfulness, lifecycle tests and rendered evidence pass. |
| [#259](https://github.com/RonildoBraga/lauder/issues/259) Focused fighter overlap | Open | In progress: bounded side-positioning correction, preserving collision and committed actions. Retain both trace baselines and compare multiple frame schedules before claiming improvement. |

## Completion gates

- Record the addressing source, checks and rendered evidence on #258/#259; do not infer success from a plan or a single favourable trace. #259's independently recorded high-overlap run and the earlier low-overlap run both remain valid baseline evidence.
- Freeze and review the final release source. Verify signing, packaged mannequin data, archive provenance and the complete standard check before uploading once through the [release workflow](https://github.com/RonildoBraga/lauder/blob/fe92800895f0b20a91addb6d6afd0f616c75c44b/CONTRIBUTING.md#reproducible-release-command).
- Keep #243 pending until Apple confirms successful processing and actual access for the existing testers. Upload-command success alone is insufficient. Record exact version/build/source and testing notes in the plan and issues.
- Close optional proposals as **not planned for this preview**, with the retained issue links above. Their acceptance checklists stay incomplete where work was not done; a later focused assignment can revisit them.
- Record all child outcomes before archiving #240. Update this snapshot or link the final disposition comments after the GitHub mutations actually succeed.

## Preservation and acceptance

Main and the preview stack remain separate and unmerged. Issue closure and TestFlight delivery do not authorise merging the stack or a public App Store submission. The [bridge checkpoints](../milestones/bridge-prototype.md), source assets, private archives/dSYMs, release receipts and useful recordings remain preserved.

The broad cleanup proposal #252 is not evidence that every listed worktree, branch or Simulator is disposable. Unique recordings, signed products and other valuable data require a current itemised audit and explicit authorisation for their removal. No destructive cleanup is claimed here.

Simulator tests establish repeatable implementation behaviour and rendered readability. They do not establish physical touch/controller comfort, audio, sustained phone performance or whether the game is enjoyable. Those remain human feedback gates after delivery, rather than open technical issues used to imply acceptance.

## Verified closeout

Fresh GitHub readback after the final closures on 28 November 2026 confirms **zero open issues**. All 22 issues in the snapshot above are closed, with individual addressing or disposition comments:

- **Completed (9):** #234, #236, #238, #241, #243, #253, #256, #258 and #259. Research, implemented technical slices and their actual deliveries are complete; human gameplay acceptance is separate.
- **Not planned for this preview (13):** #225, #240, #244, #245, #246, #247, #248, #249, #250, #251, #252, #254 and #257. Superseded work and broader/unimplemented proposals remain preserved in those issues; their incomplete acceptance items are not marked delivered.

[PR #260](https://github.com/RonildoBraga/lauder/pull/260) addresses #258/#259 on checked and recorded source `5626130`. [PR #261](https://github.com/RonildoBraga/lauder/pull/261) freezes release source `84747be20df6dfc85c049dbbaf2fab4ca8f6b8fc`; the [delivery record](../history/prototype-plan-through-build-57.md#internal-testflight-build-49--available) verifies internal **0.1.0 (49)**, successful Apple processing, exact testing notes and unchanged existing-tester access. Closure follows those verified outcomes, not upload-command success alone.

The superseded two-leader [PR #228](https://github.com/RonildoBraga/lauder/pull/228) is closed unmerged, retaining its branch and milestone. Main and the current preview stack remain unmerged. No broad historical cleanup was performed; authored assets, unique evidence and checkpoints are preserved. The next gate is human feedback on build 49, rather than implementation of every retired proposal.
