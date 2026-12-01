import Foundation
import Testing

@testable import Lauder

@MainActor
struct GameStartupTests {
  @Test func initializationDoesNotCreateConsumersBeforeDefinitionsAreChecked() {
    let game = Game()
    #expect(game.world == nil && game.failure == nil)
  }

  @Test func missingOrMalformedLayoutShowsGuidanceWithoutConstructingAWorld() {
    let readers: [@MainActor @Sendable () throws -> Data] = [
      { throw CocoaError(.fileNoSuchFile) },
      { Data("{not-json}".utf8) },
      { Data("{\"version\":2,\"id\":\"house\",\"layout\":{}}".utf8) },
    ]
    for read in readers {
      let game = Game()
      var constructed = 0
      game.prepare(
        read: read,
        build: {
          constructed += 1
          return GameWorld()
        })
      #expect(constructed == 0 && game.world == nil)
      #expect(game.failure == Game.assetFailureMessage)
    }
  }

  @Test func validLayoutWithInvalidPresentationCannotStartSimulation() throws {
    var document = try #require(
      JSONSerialization.jsonObject(with: Game.worldData()) as? [String: Any])
    var presentation = document["presentation"] as! [String: Any]
    var stage = presentation["stage"] as! [String: Any]
    var bindings = stage["bindings"] as! [String: String]
    bindings["shortcutDoor"] = "missing-door"
    stage["bindings"] = bindings
    presentation["stage"] = stage
    document["presentation"] = presentation
    let data = try JSONSerialization.data(withJSONObject: document)
    _ = try WorldDefinition.load(data: data)
    let game = Game()
    var constructed = 0
    game.prepare(
      read: { data },
      build: {
        constructed += 1
        return GameWorld()
      })
    #expect(constructed == 0 && game.world == nil)
    #expect(game.failure == Game.assetFailureMessage)
  }

  @Test func failedPreparationDoesNotSilentlyRetryOrCreateInputConsumers() throws {
    let game = Game()
    var reads = 0
    var constructed = 0
    game.prepare(
      read: {
        reads += 1
        throw CocoaError(.fileReadCorruptFile)
      },
      build: {
        constructed += 1
        return GameWorld()
      })
    game.prepare(
      read: {
        reads += 1
        return try Game.worldData()
      },
      build: {
        constructed += 1
        return GameWorld()
      })
    #expect(reads == 1 && constructed == 0 && game.world == nil)
    #expect(game.failure == Game.assetFailureMessage)
  }

  @Test func successfulPreparationRetainsOneWorldAcrossRepeatedViewTasks() throws {
    let game = Game()
    let data = try Game.worldData()
    var reads = 0
    var constructed = 0
    game.prepare(
      read: {
        reads += 1
        return data
      },
      build: {
        constructed += 1
        return GameWorld()
      })
    let first = try #require(game.world)
    #expect(game.failure == nil)
    game.prepare(
      read: {
        reads += 1
        throw CocoaError(.fileReadCorruptFile)
      },
      build: {
        constructed += 1
        return GameWorld()
      })
    #expect(game.world === first && reads == 1 && constructed == 1 && game.failure == nil)
  }
}
