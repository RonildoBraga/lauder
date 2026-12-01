#if DEBUG
  import Foundation
  import Metal

  /// Readiness for the real playable renderer or an explicitly frozen house comparison.
  @MainActor
  final class HouseLightingCapture {
    private let view: String
    private let token: String
    private let initialClock: Float
    private let isStatic: Bool
    private var frames = 0

    init(view: String, token: String, initialClock: Float, isStatic: Bool) {
      self.view = view
      self.token = token
      self.initialClock = initialClock
      self.isStatic = isStatic
    }

    func tick(
      snapshot: () -> [String: Any], viewport: [Float], displayScale: Float, ruleClock: Float
    ) {
      guard viewport.count == 4, viewport[2] > 0, viewport[3] > 0 else { return }
      frames += 1
      guard frames == 20 else { return }
      let metal = MTLCreateSystemDefaultDevice()
      #if targetEnvironment(simulator)
        let runtime = "iOS Simulator"
      #else
        let runtime = "physical Apple device"
      #endif
      let report: [String: Any] = [
        "version": 1, "state": "ready", "view": view, "token": token,
        "staticFixture": isStatic, "initialRuleClock": initialClock, "ruleClock": ruleClock,
        "viewportRectPoints": viewport, "displayScale": displayScale,
        "lighting": snapshot(),
        "metal": [
          "runtime": runtime, "name": metal?.name ?? "unavailable",
          "supportsApple6": metal?.supportsFamily(.apple6) ?? false,
        ],
      ]
      let path = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("house-lighting-comparison.json")
      do {
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]).write(
          to: path, options: .atomic)
      } catch { assertionFailure("Could not record house lighting readiness: \(error)") }
    }
  }
#endif
