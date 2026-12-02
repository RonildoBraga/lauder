# House sound and effects: runtime audit

**Status: investigation, not an adopted feature.** This is the source-audit preparation for [#330](https://github.com/RonildoBraga/lauder/issues/330), dated 2 December 2026, against quality candidate `3195892f71be0017c7cda245a54eb2d52a6dc6e3`. Claude's [Part A](https://github.com/RonildoBraga/lauder/issues/330#issuecomment-7325590689) records sources, licences and reference-game measurements. The runtime comparisons below wait for the #327 integration, as the issue requires. No new sound, effect, dependency, phone install or release is introduced here.

## What happens today

The rules emit outcomes; presentation consumes them after fixed-step simulation. [`DuelSimulation`](../../apple/sources/gameplay/DuelSimulation.swift) owns combat phases/events, [`DungeonRun`](../../apple/sources/gameplay/DungeonRun.swift) owns exploration events, [`GameWorld`](../../apple/sources/world/GameWorld.swift) drains the events once, and [`DuelStage`](../../apple/sources/world/DuelStage.swift) maps only combat events to three sounds. [`Mannequin`](../../apple/sources/world/Mannequin.swift) consumes the accepted pose and hit-flash state.

The table is checked against that source, not a claim that every case has been heard or recorded. “Silent” means no sound is scheduled by the current mapping.

| Event | Current audio | Current visual/state feedback | Candidate improvement and gameplay need |
| --- | --- | --- | --- |
| Hero attack reaches its active phase | Generated `sword-swing` | Committed slash pose | Selected slash plus a separate contact layer: distinguish a miss from a hit |
| Sentry sweep/thrust reaches its active phase | Same swing, same gain | Different accepted poses; conservative ground warning during wind-up | Different attack cues; hear preparation without watching every opponent |
| Hit on hero/enemy | Same generated `strike-body` | 0.16-second white flash, recoil and HUD observation | Distinguish hit taken from hit landed; leave flash colour unchanged until comparison |
| Block | Generated `strike-block` | Guard pose and HUD observation | Selected shield clash; reinforce a successful defence |
| Guard break | Same block followed by body-hit | Stagger, damage/recoil; the following hit observation overwrites guard-break text | Distinct break cue while preserving the legitimate impact layer |
| Dodge / actual evasion | Silent | Dodge pose/displacement; “Evaded” only on an actual invulnerable contact | One cue for an accepted Dodge, not every button press; do not double it for evasion |
| Encounter starts / clears | Silent | Encounter/opponent state, cleared marker and HUD change | Optional restrained alert/clear confirmation; avoid announcing hidden enemies through floors |
| Medical reserve / cellar package | Silent | Health/progress, available-to-spent marker and HUD change | Separate confirmation for healing and the mission item |
| Shortcut opens | Silent | Gate/control state changes and HUD observation | One latch confirmation; ordinary doorways are not animated doors |
| Mission completion / defeat | No dedicated cue | Outcome HUD; defeat pose | A short outcome cue, without extending Retry timing |
| Walk / sprint / stair travel | Silent | Displacement-driven animation and elevation | Quiet footsteps only after a reliable travelled-step trigger is defined |
| Focus / held Guard / menu / Retry / Restart | Silent | Ring, poses or interface transition | Add UI sounds only if they clarify a result; never on each held-input tick |
| Courtyard / house / cellar ambience | None | Native sunset/candle lighting and cutaways | One quiet bed first, only after mix and memory checks |
| Phone/controller vibration | None | Existing screen feedback only | Separate maintainer choice; physical validation and an off setting required |

The current native-house renderer remains the selected Release direction. Retained sprite controls must consume the same outcomes; an effect must not introduce a second hit, animation or gameplay clock.

## Ownership and lifecycle findings

- There is one prepared `AVAudioPlayer` per generated clip at volume 0.35. Every trigger resets `currentTime` to zero. Same-clip events can interrupt one another; this is a consequence of the code, not a measured audibility result.
- Both rule queues are bounded to 32 events and drained with `takeEvents()`. They do not deduplicate. Multiple hits in one display frame can represent different opponents; a guard break is followed by a valid body hit. Do not “fix” overlap by collapsing all equal events.
- `DuelEvent` carries the hero/enemy side but no opponent ID, attack kind, contact position or floor. For `.hit`, the side is the struck actor. A defeated opponent may already be removed when presentation receives the events. Spatial effects cannot reliably recover their location from the surviving scene actors.
- `GameWorld.cancelPending()` interrupts pending work, discards queued events and calls `stopFeedback()`. Pause, app activity and input-source changes already use cancellation. Preserve this path; resume must not replay a wind-up, contact or pickup cue. Owed combat recovery remains a rule, not an audio concern.
- There is no explicit audio session configuration or audio-only interruption/route-change handling in the current app source. Apple's default [`soloAmbient`](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/soloambient) is nonmixable. An explicit [`ambient`](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/ambient) session is the proposed game policy: mix with other audio and respect the Silent switch. Actual phone behaviour remains unverified.

The smallest useful owner is a main-actor audio consumer outside scene construction, called from the existing drained-event transaction. It can preload a selected subset, own bounded voices and stop/discard them through the existing lifecycle path. `DungeonRun` and `DuelSimulation` must retain no AVFAudio or RealityKit dependencies. Pass event-time identity/position/kind only where a chosen cue needs them; no generic event bus, second event queue or new command system is justified.

## Asset size and evidence limits

Measured from committed WAV headers and filesystem lengths with Python's standard `wave` module; values are bytes, not MiB:

| Files | WAV bytes | PCM sample bytes | Meaning |
| --- | ---: | ---: | --- |
| Three active generated clips | 77,748 | 77,616 | Current packaged sound set |
| All 41 selected library files | 18,769,818 | 18,768,014 | Source library, not packaged |
| Two library ambience loops | 16,739,592 | 16,739,504 | Most of the library's sample data; approximately 95.48 and 94.31 seconds |
| Remaining 39 library files | 2,030,226 | 2,028,510 | Short-cue candidates, not a proposed all-at-once payload |

The library is mono 44.1-kHz, 16-bit PCM. Its peak normalisation does not make all clips equally loud to a listener. Voice count, decode buffers, audio-session setup, mixing and GPU/frame costs are **not** established by these file sizes. No performance superiority is claimed for an engine or a pool.

The source-bound Simulator defence recording used for the preceding quality pass contains one H.264 video stream and **no audio stream**, verified with `ffprobe`. It cannot establish what was heard, cue alignment to the audio device, or mixing quality. Part B needs an actual audio-bearing recording and a documented common timing reference; a silent gameplay video plus an imagined soundtrack is not sufficient. Private validation records stay outside Git.

The [sound manifest](../../sounds/library.json), [library policy](../../sounds/README.md) and validator preserve source/licence/hash records. Current [`contracts.py`](../../apple/scripts/contracts.py) deliberately equates `CombatSound`, packaged WAV names and the generator registry. Wiring a downloaded subset requires an explicit provenance-aware contract update, not bypassing the check or silently copying all 41 files into app content.

These are concrete audition candidates from the maintainer-selected roles, not a claim about how good they sound. Filenames are their manifest identifiers:

| Role | File under `sounds/library/` | Seconds | WAV bytes |
| --- | --- | ---: | ---: |
| Hero swing | `slash-swing.wav` | 0.148 | 13,090 |
| Sentry swing | `sentry-swing-sword-7.wav` | 0.626 | 55,278 |
| Body contact | `hit-knife-slice.wav` | 0.388 | 34,248 |
| Block | `block-sword-clash-01.wav` | 1.079 | 95,170 |
| Guard break | `guard-break-metal-hammer-hit-02.wav` | 1.342 | 118,368 |
| Sentry preparation | `windup-metal-knife-scrape-01.wav` | 1.319 | 116,384 |
| Accepted Dodge | `dodge-cloth.wav` | 0.338 | 29,846 |
| Healing | `heal-bottle.wav` | 0.388 | 34,230 |
| Package recovered | `pickup-handle-small-leather.wav` | 0.177 | 15,686 |
| Shortcut opened | `latch-metal-latch.wav` | 0.227 | 20,056 |

Together these ten files total 532,356 bytes. The preparation clip lasts longer than either current sentry wind-up; audition its actual onset/tail rather than stretching, trimming or retiming combat automatically.

All ten peak at −1.00 dBFS, but their integrated sample RMS ranges from −30.34 dBFS (block) to −17.28 dBFS (healing): a 13.06 dB spread. This calculation includes the whole file and its decay; it is not LUFS, perceived loudness or an instruction to match RMS. Contextual audition and measured summed headroom must guide gain choices.

## Bounded comparison plan

After the #327 integration, use one unmerged comparison branch. Keep rules, timings, camera, lighting, collision and input mappings unchanged. First record the current renderer and the same controlled event sequence. Compare prepared players against a small bounded player pool using identical files/events; test an engine/node pool only if overlap, scheduling or measurements demonstrate a need. Apple's [`AVAudioPlayer`](https://developer.apple.com/documentation/avfaudio/avaudioplayer) supports simultaneous players and per-player gain/pan; its documentation recommends `AVAudioEngine` for advanced playback. Neither statement establishes the cheapest option for this app.

| Comparison | Change to audition | Keep fixed | Acceptance evidence |
| --- | --- | --- | --- |
| 1. Contact readability | Selected swing, body contact and block cues; preserve simultaneous independent contacts | White flash, damage/stamina and all phase durations | Miss, hit landed, hit taken, block and guard break; two same-clip contacts without clipping the first |
| 2. Preparation and escape | A sentry preparation cue at one explicit accepted phase boundary; one accepted-Dodge cloth cue | Current wind-up/active timing, warnings and Dodge legality | Rejected input is silent; Pause/source change cancels; resume does not replay; no cue from concealed actors without an agreed audibility rule |
| 3. Exploration confirmation | Separate medical-reserve, package and shortcut confirmations; optional pooled plain-shape marker shown as an explicit comparison | Existing marker locations, automatic trigger rules and Retry/Restart semantics | Once per real event; full-health medicine unchanged; no repeated cue from a spent marker; no replay after return to app |

A preparation cue at the start of Lauder's 0.65/0.95-second wind-up warns earlier than Claude's Eitr reference measurements. A cue nearer active contact is a separate comparison. Do not shorten combat phases merely to match reference audio. Exact choices and results belong in the eventual comparison evidence.

Contacts and exploration confirmations already have sufficient events for nonspatial playback. Only accepted preparation and Dodge need new events: emit them once where the rules accept those actions. Keep them payload-free for a nonspatial comparison, or carry actor identity and action kind only if the comparison needs that distinction. Position/floor payloads belong to a demonstrated spatial-audio need, not this first slice.

Measurement must separate:

1. **Behaviour:** event/voice traces, actual overlap, lifecycle cancellation and audio-bearing capture alignment.
2. **Simulator diagnostic cost:** warm/cold setup, main-thread submission time, allocation/voice count and matched-route timing, recording the toolchain and output route. A fast asynchronous `play()` call does not measure the audio thread or prove 60 fps.
3. **Phone acceptance:** Release Instruments frame pacing, CPU/GPU/memory, Silent switch, background music, interruptions/headphone routing and touch/controller behaviour. These need their own go-ahead and cannot be replaced by Simulator/Mac measurements.

## Recommended order and maintainer choices

The proposed first slice, in order:

1. Explicit audio-session policy, bounded overlap and cancellation tests.
2. Differentiate swings, contacts and blocks with a small selected library subset.
3. Add accepted preparation/Dodge cues if the comparison is clearer.
4. Confirm healing, package recovery and shortcut opening.
5. Add quiet travelled footsteps, then audition one ambience bed after measuring its actual cost.

Keep camera shake/jolt, red versus white flash, vibration, music and particle/flipbook effects as independent choices. Start visual comparisons with existing materials or pooled plain shapes; a new sprite capture path or emitter is not required for this audio investigation. No choice here is recorded as maintainer approval.

**Remaining for #330:** actual comparisons, audio-bearing recordings, measured runtime costs, review and a decision pack. The source audit is not completion of the issue. [#346](https://github.com/RonildoBraga/lauder/issues/346) independently retains the current house's optimized Release phone-performance gate.
