#if DEBUG && targetEnvironment(simulator)
  import AVFAudio
  import Foundation

  /// A player seam for deterministic voice-policy tests, without relying on an audio device.
  @MainActor
  protocol AudioComparisonPlayer: AnyObject {
    var isPlaying: Bool { get }
    var volume: Float { get set }
    var currentTime: TimeInterval { get set }
    func prepareToPlay() -> Bool
    func play() -> Bool
    func stop()
  }

  extension AVAudioPlayer: AudioComparisonPlayer {}

  /// Unadopted Simulator experiment. Events remain authoritative; no audio changes rules.
  @MainActor
  final class AudioComparison {
    enum Mode: String, CaseIterable, Sendable, Encodable {
      case baseline, pool, contacts, actions, exploration
    }

    enum Cue: String, Sendable, Encodable {
      case swing = "sword-swing"
      case body = "strike-body"
      case block = "strike-block"
      case heroSwing = "slash-swing"
      case sentrySwing = "sentry-swing-sword-7"
      case contact = "hit-knife-slice"
      case shield = "block-sword-clash-01"
      case guardBreak = "guard-break-metal-hammer-hit-02"
      case preparation = "windup-metal-knife-scrape-01"
      case dodge = "dodge-cloth"
      case heal = "heal-bottle"
      case package = "pickup-handle-small-leather"
      case shortcut = "latch-metal-latch"

      var generated: Bool { self == .swing || self == .body || self == .block }
    }

    struct Summary: Encodable {
      let mode: Mode
      let prepareNs: UInt64
      let preparedPlayers: Int
      var playCalls = 0
      var requests = 0
      var baselineUnverified = 0
      var playSucceeded = 0
      var playFailed = 0
      var droppedClipLimit = 0
      var droppedGlobalLimit = 0
      var droppedInterrupted = 0
      var sameClipOverlap = 0
      var maximumActive = 0
      var submissionNs: UInt64 = 0
      var maximumSubmissionNs: UInt64 = 0
      var stops = 0
      var stopNs: UInt64 = 0
      var omittedTraces = 0
    }

    private struct Trace: Encodable {
      let elapsedNs: UInt64
      let cue: Cue?
      let result: String
      let active: Int
    }

    private struct Clip {
      let cue: Cue
      let voices: [any AudioComparisonPlayer]
    }

    enum Failure: Error {
      case libraryRequired
      case missingGeneratedClip(String)
      case preparationFailed(String)
    }

    static let voicesPerClip = 3
    static let maximumVoices = 8
    static let traceLimit = 1_024
    let mode: Mode
    var prepareNs: UInt64 { summary.prepareNs }
    private(set) var summary: Summary
    private let baselinePlayback: @MainActor ([DuelEvent]) -> Void
    private var clips: [Clip] = []
    private var combatEvents: [DuelEvent] = []
    private var traces: [Trace] = []
    private var sessionObservers: [NotificationCenter.ObservationToken] = []
    private var interrupted = false
    private let started: UInt64

    convenience init(
      mode: Mode, library: URL?, baselinePlayback: @escaping @MainActor ([DuelEvent]) -> Void
    ) throws {
      try self.init(
        mode: mode, library: library, baselinePlayback: baselinePlayback,
        playerFactory: { try AVAudioPlayer(contentsOf: $0) }, configureSession: true)
    }

    /// Tests inject players and leave the shared audio session untouched.
    init(
      mode: Mode, library: URL?, baselinePlayback: @escaping @MainActor ([DuelEvent]) -> Void,
      playerFactory: @MainActor (URL) throws -> any AudioComparisonPlayer,
      configureSession: Bool = false
    ) throws {
      let began = DispatchTime.now().uptimeNanoseconds
      started = began
      self.mode = mode
      self.baselinePlayback = baselinePlayback
      summary = Summary(mode: mode, prepareNs: 0, preparedPlayers: 0)
      combatEvents.reserveCapacity(32)
      traces.reserveCapacity(Self.traceLimit)
      if mode != .baseline {
        if configureSession { try AVAudioSession.sharedInstance().setCategory(.ambient) }
        for cue in Self.cues(for: mode) {
          let url: URL
          if cue.generated {
            guard let resource = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav")
            else { throw Failure.missingGeneratedClip(cue.rawValue) }
            url = resource
          } else {
            guard let library else { throw Failure.libraryRequired }
            url = library.appendingPathComponent(cue.rawValue).appendingPathExtension("wav")
          }
          var voices: [any AudioComparisonPlayer] = []
          for _ in 0..<Self.voicesPerClip {
            let player = try playerFactory(url)
            // Same gain as the baseline keeps the pool control matched. Downloaded cues use
            // conservative gain, not a claim of equal perceived loudness or an accepted mix.
            player.volume = cue.generated ? 0.35 : 0.25
            guard player.prepareToPlay() else { throw Failure.preparationFailed(cue.rawValue) }
            voices.append(player)
          }
          clips.append(Clip(cue: cue, voices: voices))
        }
        if configureSession {
          let center = NotificationCenter.default
          sessionObservers = [
            center.addObserver(of: AVAudioSession.self, for: .didBecomeInactive) {
              [weak self] message in
              switch message.deactivationResult {
              case .systemInterruption: self?.audioSessionInactive(systemInterruption: true)
              case .appDeactivated: self?.audioSessionInactive(systemInterruption: false)
              @unknown default: self?.audioSessionInactive(systemInterruption: true)
              }
            },
            center.addObserver(of: AVAudioSession.self, for: .resumptionRecommendation) {
              [weak self] message in
              self?.audioSessionResumption(message.recommendation)
            },
          ]
        }
      }
      summary = Summary(
        mode: mode, prepareNs: DispatchTime.now().uptimeNanoseconds - began,
        preparedPlayers: clips.count * Self.voicesPerClip)
    }

    isolated deinit {
      sessionObservers.forEach(NotificationCenter.default.removeObserver)
      for clip in clips { for voice in clip.voices { voice.stop() } }
    }

    private static func cues(for mode: Mode) -> [Cue] {
      switch mode {
      case .baseline: []
      case .pool: [.swing, .body, .block]
      case .contacts: [.heroSwing, .sentrySwing, .contact, .shield, .guardBreak]
      case .actions: [.swing, .body, .block, .preparation, .dodge]
      case .exploration: [.swing, .body, .block, .heal, .package, .shortcut]
      }
    }

    private func cue(for event: DungeonEvent) -> Cue? {
      if case .combat(let combat) = event {
        switch combat {
        case .swung(let side):
          return mode == .contacts ? (side == .hero ? .heroSwing : .sentrySwing) : .swing
        case .hit: return mode == .contacts ? .contact : .body
        case .blocked: return mode == .contacts ? .shield : .block
        case .guardBroken: return mode == .contacts ? .guardBreak : .block
        case .actionStarted(.hero, .dodge): return mode == .actions ? .dodge : nil
        case .actionStarted(.enemy, .sweep), .actionStarted(.enemy, .thrust):
          return mode == .actions ? .preparation : nil
        default: return nil
        }
      }
      guard mode == .exploration else { return nil }
      switch event {
      case .healed: return .heal
      case .suppliesRecovered: return .package
      case .shortcutOpened: return .shortcut
      default: return nil
      }
    }

    func play(_ events: [DungeonEvent]) {
      let began = DispatchTime.now().uptimeNanoseconds
      summary.playCalls += 1
      if mode == .baseline {
        combatEvents.removeAll(keepingCapacity: true)
        for event in events {
          if case .combat(let combat) = event { combatEvents.append(combat) }
          if let cue = cue(for: event) {
            summary.requests += 1
            summary.baselineUnverified += 1
            trace(cue, result: "baseline-request-unverified", active: 0)
          }
        }
        if !combatEvents.isEmpty { baselinePlayback(combatEvents) }
      } else {
        for event in events { if let cue = cue(for: event) { submit(cue) } }
      }
      let cost = DispatchTime.now().uptimeNanoseconds - began
      summary.submissionNs += cost
      summary.maximumSubmissionNs = max(summary.maximumSubmissionNs, cost)
    }

    private func submit(_ cue: Cue) {
      summary.requests += 1
      if interrupted {
        summary.droppedInterrupted += 1
        trace(cue, result: "drop-interrupted", active: 0)
        return
      }
      guard let clip = clips.first(where: { $0.cue == cue }) else { return }
      let active = clips.reduce(0) { count, item in
        count + item.voices.reduce(0) { $0 + ($1.isPlaying ? 1 : 0) }
      }
      guard let player = clip.voices.first(where: { !$0.isPlaying }) else {
        summary.droppedClipLimit += 1
        trace(cue, result: "drop-clip-limit", active: active)
        return
      }
      guard active < Self.maximumVoices else {
        summary.droppedGlobalLimit += 1
        trace(cue, result: "drop-global-limit", active: active)
        return
      }
      let overlapping = clip.voices.contains { $0.isPlaying }
      player.currentTime = 0
      if player.play() {
        summary.playSucceeded += 1
        if overlapping { summary.sameClipOverlap += 1 }
        summary.maximumActive = max(summary.maximumActive, active + 1)
        trace(cue, result: "play-returned-true-not-proof-of-hearing", active: active + 1)
      } else {
        summary.playFailed += 1
        trace(cue, result: "play-returned-false", active: active)
      }
    }

    func stop() {
      let began = DispatchTime.now().uptimeNanoseconds
      for clip in clips {
        for voice in clip.voices {
          voice.stop()
          voice.currentTime = 0
        }
      }
      combatEvents.removeAll(keepingCapacity: true)
      summary.stops += 1
      summary.stopNs += DispatchTime.now().uptimeNanoseconds - began
      trace(nil, result: "stop-and-discard", active: 0)
    }

    func audioSessionInactive(systemInterruption: Bool) {
      if systemInterruption { interrupted = true }
      stop()
    }

    func audioSessionResumption(_ recommendation: AVAudioSession.ResumptionRecommendation) {
      interrupted = recommendation != .shouldResume
      // A positive recommendation resumes no clip. Only fresh future events may play.
    }

    private func trace(_ cue: Cue?, result: String, active: Int) {
      guard traces.count < Self.traceLimit else {
        summary.omittedTraces += 1
        return
      }
      traces.append(
        Trace(
          elapsedNs: DispatchTime.now().uptimeNanoseconds - started, cue: cue,
          result: result, active: active))
    }

    func writeReport(to url: URL) throws {
      struct Report: Encodable {
        let schema = 1
        let note = "Debug comparison; play() success is not evidence that audio was heard."
        let preparationNote =
          "prepareNs covers initialization. AVAudioPlayer.stop releases readiness; a later play "
          + "automatically prepares again, included in submissionNs. No warm-latency guarantee."
        let summary: Summary
        let voicesPerClip: Int
        let maximumVoices: Int
        let generatedGain: Float
        let libraryGain: Float
        let traces: [Trace]
      }
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      let report = Report(
        summary: summary, voicesPerClip: Self.voicesPerClip, maximumVoices: Self.maximumVoices,
        generatedGain: 0.35, libraryGain: 0.25, traces: traces)
      try encoder.encode(report).write(to: url, options: .atomic)
    }
  }
#endif
