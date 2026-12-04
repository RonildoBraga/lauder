import AVFAudio
import Foundation

/// Immediate, bounded sound playback; no queue, gameplay clock or automatic clip resumption.
@MainActor
final class CombatFeedback {
  private let submit: (CombatSound) -> Void
  private let stopPlayers: () -> Void
  private enum SessionState { case ready, interrupted, awaitingUser, activating }
  private var state = SessionState.ready
  private var generation = 0
  private let activate: () async -> Bool
  private var observers: [NotificationCenter.ObservationToken] = []

  convenience init() {
    // Ambient respects Silent mode and allows the player's other audio to keep playing.
    // If category configuration fails, keep the game playable without taking over that audio.
    var players: [CombatSound: AVAudioPlayer] = [:]
    let sessionReady = Self.prepareAudio(
      configure: {
        let session = AVAudioSession.sharedInstance()
        if session.category != .ambient { try session.setCategory(.ambient) }
      },
      prepare: {
        for cue in CombatSound.allCases {
          guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav"),
            let player = try? AVAudioPlayer(contentsOf: url)
          else { preconditionFailure("A checked combat sound could not load: \(cue.rawValue)") }
          player.volume = cue == .prepareSweep || cue == .prepareThrust ? 0.25 : 0.35
          player.prepareToPlay()
          players[cue] = player
        }
      })
    self.init(
      play: { cue in
        guard sessionReady, let player = players[cue] else { return }
        player.currentTime = 0
        player.play()
      },
      stop: {
        for player in players.values {
          player.stop()
          player.currentTime = 0
        }
      },
      activate: {
        guard sessionReady else { return false }
        return (try? await AVAudioSession.sharedInstance().activate()) == true
      })
    let center = NotificationCenter.default
    observers = [
      center.addObserver(of: AVAudioSession.self, for: .didBecomeInactive) { [weak self] message in
        switch message.deactivationResult {
        case .appDeactivated: self?.stop()
        case .systemInterruption: self?.sessionInterrupted()
        @unknown default: self?.sessionInterrupted()
        }
      },
      center.addObserver(of: AVAudioSession.self, for: .didBecomeActive) { [weak self] _ in
        self?.sessionBecameActive()
      },
      center.addObserver(of: AVAudioSession.self, for: .resumptionRecommendation) {
        [weak self] message in
        self?.sessionMayResume(message.recommendation == .shouldResume)
      },
    ]
  }

  /// Player preparation may activate the session, so it must share the configuration gate.
  static func prepareAudio(configure: () throws -> Void, prepare: () -> Void) -> Bool {
    do { try configure() } catch { return false }
    prepare()
    return true
  }

  /// Tests inject immediate playback without changing the shared system audio session.
  init(
    play: @escaping (CombatSound) -> Void, stop: @escaping () -> Void,
    activate: @escaping () async -> Bool = { true }
  ) {
    submit = play
    stopPlayers = stop
    self.activate = activate
  }

  isolated deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
    stopPlayers()
  }

  func play(_ events: [DuelEvent]) {
    guard state == .ready else { return }
    // Same-cue contacts in one fixed-step batch share one voice; no escalating voice pool.
    var submitted = Set<CombatSound>()
    for event in events {
      if let cue = CombatSound.cue(for: event), submitted.insert(cue).inserted { submit(cue) }
    }
  }

  func stop() {
    generation += 1
    if state == .activating { state = .awaitingUser }
    stopPlayers()
  }

  func sessionInterrupted() {
    state = .interrupted
    stop()
  }

  func sessionMayResume(_ allowed: Bool) {
    generation += 1
    state = allowed ? .ready : .awaitingUser
    // Dropped events/clips are never replayed. Only a subsequent fresh event may sound.
  }

  func sessionBecameActive() {
    generation += 1
    state = .ready
  }

  /// A negative recommendation suspends automatic playback, not all future player intent.
  /// Activation must actually succeed; foregrounding alone never clears a live interruption.
  @discardableResult
  func resumeAfterUserInput() -> Task<Void, Never>? {
    guard state == .awaitingUser else { return nil }
    state = .activating
    let accepted = generation
    return Task { [weak self] in
      guard let self else { return }
      let active = await activate()
      guard generation == accepted else { return }
      state = active ? .ready : .awaitingUser
    }
  }
}
