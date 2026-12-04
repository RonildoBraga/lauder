import AVFAudio
import Foundation

/// Immediate, bounded sound playback; no queue, gameplay clock or automatic clip resumption.
@MainActor
final class CombatFeedback {
  private let submit: (CombatSound) -> Void
  private let stopPlayers: () -> Void
  private var interrupted = false
  private var observers: [NotificationCenter.ObservationToken] = []

  convenience init() {
    var players: [CombatSound: AVAudioPlayer] = [:]
    for cue in CombatSound.allCases {
      guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav"),
        let player = try? AVAudioPlayer(contentsOf: url)
      else { preconditionFailure("A checked combat sound could not load: \(cue.rawValue)") }
      player.volume = cue == .prepareSweep || cue == .prepareThrust ? 0.25 : 0.35
      player.prepareToPlay()
      players[cue] = player
    }
    // Ambient respects Silent mode and allows the player's other audio to keep playing.
    // If category configuration fails, keep the game playable without taking over that audio.
    let sessionReady: Bool
    do {
      try AVAudioSession.sharedInstance().setCategory(.ambient)
      sessionReady = true
    } catch { sessionReady = false }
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
      center.addObserver(of: AVAudioSession.self, for: .resumptionRecommendation) {
        [weak self] message in
        self?.sessionMayResume(message.recommendation == .shouldResume)
      },
    ]
  }

  /// Tests inject immediate playback without changing the shared system audio session.
  init(play: @escaping (CombatSound) -> Void, stop: @escaping () -> Void) {
    submit = play
    stopPlayers = stop
  }

  isolated deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
    stopPlayers()
  }

  func play(_ events: [DuelEvent]) {
    guard !interrupted else { return }
    // Same-cue contacts in one fixed-step batch share one voice; no escalating voice pool.
    var submitted = Set<CombatSound>()
    for event in events {
      if let cue = CombatSound.cue(for: event), submitted.insert(cue).inserted { submit(cue) }
    }
  }

  func stop() { stopPlayers() }

  func sessionInterrupted() {
    interrupted = true
    stop()
  }

  func sessionMayResume(_ allowed: Bool) {
    interrupted = !allowed
    // Dropped events/clips are never replayed. Only a subsequent fresh event may sound.
  }
}
