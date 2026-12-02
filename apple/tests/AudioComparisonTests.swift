#if DEBUG && targetEnvironment(simulator)
  import Foundation
  import Testing

  @testable import Lauder

  @MainActor
  struct AudioComparisonTests {
    private final class Player: AudioComparisonPlayer {
      var isPlaying = false
      var volume: Float = 0
      var currentTime: TimeInterval = 0
      var playCount = 0
      var playSucceeds = true
      func prepareToPlay() -> Bool { true }
      func play() -> Bool {
        playCount += 1
        isPlaying = playSucceeds
        return playSucceeds
      }
      func stop() { isPlaying = false }
    }

    private func comparison(
      _ mode: AudioComparison.Mode, players: inout [Player]
    ) throws -> AudioComparison {
      try AudioComparison(
        mode: mode, library: URL(fileURLWithPath: "/unused-test-library"),
        baselinePlayback: { _ in },
        playerFactory: { _ in
          let player = Player()
          players.append(player)
          return player
        })
    }

    @Test func baselineUsesOnlyTheExistingCallbackAndDoesNotClaimPlaybackSuccess() throws {
      var batches: [[DuelEvent]] = []
      let comparison = try AudioComparison(
        mode: .baseline, library: nil, baselinePlayback: { batches.append($0) },
        playerFactory: { _ in
          Issue.record("Baseline must create no players")
          return Player()
        })
      comparison.play([.combat(.swung(.hero)), .suppliesRecovered, .combat(.blocked)])
      #expect(batches == [[.swung(.hero), .blocked]])
      #expect(comparison.summary.preparedPlayers == 0)
      #expect(comparison.summary.requests == 2 && comparison.summary.baselineUnverified == 2)
      #expect(comparison.summary.playSucceeded == 0)
    }

    @Test func independentSameClipVoicesOverlapAndExcessNeverRestartsThem() throws {
      var players: [Player] = []
      let audio = try comparison(.pool, players: &players)
      audio.play(Array(repeating: .combat(.swung(.enemy)), count: 4))
      #expect(audio.summary.playSucceeded == 3 && audio.summary.sameClipOverlap == 2)
      #expect(audio.summary.droppedClipLimit == 1)
      #expect(players.prefix(3).allSatisfy { $0.playCount == 1 && $0.isPlaying })
    }

    @Test func globalVoiceLimitDropsInsteadOfStealingAnExistingCue() throws {
      var players: [Player] = []
      let audio = try comparison(.pool, players: &players)
      audio.play(
        Array(repeating: .combat(.swung(.hero)), count: 3)
          + Array(repeating: .combat(.hit(.enemy)), count: 3)
          + Array(repeating: .combat(.blocked), count: 3))
      #expect(audio.summary.playSucceeded == 8 && audio.summary.maximumActive == 8)
      #expect(audio.summary.droppedGlobalLimit == 1)
      #expect(players.reduce(0) { $0 + $1.playCount } == 8)
    }

    @Test func interruptionStopsAndDropsWithoutReplayingAtItsEnd() throws {
      var players: [Player] = []
      let audio = try comparison(.pool, players: &players)
      audio.play([.combat(.hit(.hero))])
      audio.audioSessionInactive(systemInterruption: true)
      #expect(players.allSatisfy { !$0.isPlaying && $0.currentTime == 0 })
      audio.play([.combat(.blocked)])
      audio.audioSessionResumption(.shouldNotResume)
      audio.play([.combat(.blocked)])
      #expect(audio.summary.droppedInterrupted == 2)
      audio.audioSessionResumption(.shouldResume)
      #expect(audio.summary.playSucceeded == 1)
      #expect(players.allSatisfy { !$0.isPlaying })
      audio.play([.combat(.blocked)])
      #expect(audio.summary.playSucceeded == 2)
      audio.stop()
      #expect(players.allSatisfy { !$0.isPlaying })
    }

    @Test func appDeactivationStopsWithoutAnIndefiniteSystemInterruptionGate() throws {
      var players: [Player] = []
      let audio = try comparison(.pool, players: &players)
      audio.play([.combat(.blocked)])
      audio.audioSessionInactive(systemInterruption: false)
      #expect(players.allSatisfy { !$0.isPlaying })
      audio.play([])
      #expect(audio.summary.playCalls == 2 && audio.summary.requests == 1)
      #expect(audio.summary.playSucceeded == 1, "An empty frame never replays a stopped cue")
      audio.play([.combat(.blocked)])
      #expect(audio.summary.playCalls == 3 && audio.summary.playSucceeded == 2)
      #expect(audio.summary.droppedInterrupted == 0)
    }

    @Test func contactMappingUsesOnlyTheFiveSelectedClips() throws {
      var names: [String] = []
      let audio = try AudioComparison(
        mode: .contacts, library: URL(fileURLWithPath: "/unused-test-library"),
        baselinePlayback: { _ in Issue.record("Selected cues must not double baseline playback") },
        playerFactory: { url in
          names.append(url.lastPathComponent)
          return Player()
        })
      audio.play([
        .combat(.swung(.hero)), .combat(.swung(.enemy)), .combat(.hit(.hero)),
        .combat(.blocked), .combat(.guardBroken),
      ])
      #expect(
        Set(names) == [
          "slash-swing.wav", "sentry-swing-sword-7.wav", "hit-knife-slice.wav",
          "block-sword-clash-01.wav", "guard-break-metal-hammer-hit-02.wav",
        ])
      #expect(audio.summary.requests == 5 && audio.summary.playSucceeded == 5)
    }

    @Test func actionsUseAcceptedStartsAndNeverDoubleAnEvasion() throws {
      var players: [Player] = []
      let audio = try comparison(.actions, players: &players)
      audio.play([
        .combat(.actionStarted(.hero, .dodge)), .combat(.evaded),
        .combat(.actionStarted(.hero, .slash)), .combat(.actionStarted(.enemy, .sweep)),
        .combat(.actionStarted(.enemy, .thrust)),
      ])
      #expect(audio.summary.requests == 3 && audio.summary.playSucceeded == 3)
    }

    @Test func explorationIgnoresOtherEventsAndReportsOnlyWhenRequested() throws {
      var players: [Player] = []
      let audio = try comparison(.exploration, players: &players)
      audio.play([.healed(40), .suppliesRecovered, .shortcutOpened, .encounterStarted(0)])
      #expect(audio.summary.requests == 3 && audio.summary.playSucceeded == 3)
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let report = directory.appendingPathComponent("audio.json")
      #expect(!FileManager.default.fileExists(atPath: report.path))
      try audio.writeReport(to: report)
      let data = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: report)) as? [String: Any])
      let summary = try #require(data["summary"] as? [String: Any])
      #expect(summary["requests"] as? Int == 3 && summary["mode"] as? String == "exploration")
    }

    @Test func failedPlayerStartIsNotReportedAsSuccessAndTracesStayBounded() throws {
      var players: [Player] = []
      let audio = try comparison(.pool, players: &players)
      for player in players { player.playSucceeds = false }
      for _ in 0..<(AudioComparison.traceLimit + 2) { audio.play([.combat(.blocked)]) }
      #expect(audio.summary.playSucceeded == 0)
      #expect(audio.summary.playFailed == AudioComparison.traceLimit + 2)
      #expect(audio.summary.omittedTraces == 2)
    }
  }
#endif
