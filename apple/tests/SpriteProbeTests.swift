#if DEBUG
  import Foundation
  import RealityKit
  import Testing

  @testable import Lauder

  @MainActor
  struct SpriteProbeTests {
    @Test func finiteCaptureHandshakeRejectsStaleAcksAndPreservesItsRuleClock() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let owner = Entity()
      owner.addChild(stage.root)
      let camera = WorldCamera()
      camera.attach(to: owner)
      let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: temporary) }
      let probe = try SpriteProbe(
        name: "native-test", documents: temporary,
        stage: stage, camera: camera, owner: owner, ruleClock: 12)
      #expect(
        probe.fixtures.count == 150 && probe.fixtures.filter { !$0.negativeExpected }.count == 146)
      let viewport: [Float] = [0, 0, 900, 420]
      for _ in 0..<4 { probe.tick(ruleClock: 12, viewport: viewport, displayScale: 2) }
      let readyURL = probe.directory.appendingPathComponent("ready.json")
      let before = try Data(contentsOf: readyURL)
      try Data("{\"epoch\":-1}".utf8).write(to: probe.directory.appendingPathComponent("ack.json"))
      for _ in 0..<5 { probe.tick(ruleClock: 12, viewport: viewport, displayScale: 2) }
      #expect(try Data(contentsOf: readyURL) == before && probe.epoch == 0)
      var seen = -1
      for _ in 0..<5000 where !probe.finished {
        probe.tick(ruleClock: 12, viewport: viewport, displayScale: 2)
        let object =
          try JSONSerialization.jsonObject(with: Data(contentsOf: readyURL)) as! [String: Any]
        let epoch = object["epoch"] as! Int
        if epoch != seen {
          seen = epoch
          try JSONSerialization.data(withJSONObject: ["epoch": epoch])
            .write(to: probe.directory.appendingPathComponent("ack.json"), options: .atomic)
        }
      }
      #expect(probe.finished && probe.failure == nil)
      let summary =
        try JSONSerialization.jsonObject(
          with:
            Data(contentsOf: probe.directory.appendingPathComponent("summary.json")))
        as! [String: Any]
      #expect(summary["state"] as? String == "complete" && summary["captures"] as? Int == 750)
      let initial = try #require(summary["initialRuleClock"] as? NSNumber)
      let final = try #require(summary["finalRuleClock"] as? NSNumber)
      #expect(initial.floatValue == 12 && final.floatValue == initial.floatValue)
    }
  }
#endif
