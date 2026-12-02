import Foundation
import Observation

/// One stable prototype world; Retry resets its rules and keeps the same scene.
@MainActor
@Observable
final class Game {
  static let assetFailureMessage = "Scene assets could not load. Please close and reopen Lauder."
  private(set) var world: GameWorld?
  private(set) var failure: String?

  /// Check both immutable packaged definitions before any layout-dependent consumer exists.
  /// A failure owns no controls or simulation; repeated view tasks cannot retry hidden work.
  func prepare(
    read: @MainActor () throws -> Data = { try Game.worldData() },
    build: @MainActor () -> GameWorld = { GameWorld() }
  ) {
    guard world == nil && failure == nil else { return }
    do {
      let data = try read()
      _ = try WorldDefinition.load(data: data)
      _ = try WorldPresentationDefinition.load(data: data)
      let prepared = build()
      #if DEBUG
        if let scenario = UserDefaults.standard.string(forKey: "LauderPlaytest") {
          prepared.startPlaytest(scenario)
        }
      #endif
      world = prepared
    } catch {
      failure = Self.assetFailureMessage
    }
  }

  static func worldData() throws -> Data {
    guard let url = Bundle.main.url(forResource: "house-level", withExtension: "json") else {
      throw WorldDefinition.Failure.invalid("missing packaged house-level resource")
    }
    return try Data(contentsOf: url)
  }
}
