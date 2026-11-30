#if DEBUG
  import Foundation
  import simd

  /// Labelled static comparison, separate from the ordinary input-driven gameplay routes.
  @MainActor
  final class HouseTextureComparison {
    private let view: String
    private let fighter: DuelFighter
    private let initialClock: Float
    private var frames = 0

    init(view: String, stage: DuelStage, camera: WorldCamera, ruleClock: Float) throws {
      self.view = view
      initialClock = ruleClock
      let position: SIMD2<Float>
      let location: DuelLocation
      let baseView = view.hasSuffix("-no-cue") ? String(view.dropLast(7)) : view
      switch baseView {
      case "workshop":
        position = [-2.5, -2]
        location = .init()
      case "entrance":
        position = [3.5, 1.5]
        location = .init()
      case "outside-east":
        position = [3.2, -3]
        location = .init()
      case "outside-west":
        position = [-19.2, -5.5]
        location = .init()
      case "outside-west-partial":
        position = [-19.8, -5.5]
        location = .init()
      case "outside-corner":
        position = [-1.5, -9.25]
        location = .init()
      case "outside-north":
        position = [-8, -8.2]
        location = .init()
      case "outside-south":
        position = [-8, 3.2]
        location = .init()
      case "stairs":
        position = DungeonLayout.stairs[0].start
        location = .init()
      case "ramp":
        position = (DungeonLayout.stairs[0].start + DungeonLayout.stairs[0].end) / 2
        location = .init(level: .ground, stair: 0)
      case "upper":
        position = [-2.5, -2]
        location = .init(level: .upper)
      case "cellar":
        position = DungeonLayout.healingPosition
        location = .init(level: .cellar)
      default: throw SpriteAtlas.Failure.invalid("unknown house comparison view")
      }
      fighter = DuelFighter(position: position, location: location, yaw: .pi / 4, health: 100)
      try stage.presentHouseTextureComparison(fighter)
      camera.reset(
        hero: position, enemy: position, isFocused: false,
        heroElevation: location.elevation(at: position))
    }

    func tick(stage: DuelStage, camera: WorldCamera, aspect: Float, ruleClock: Float) {
      precondition(ruleClock == initialClock, "A static house comparison cannot advance gameplay")
      stage.presentSpriteFixtureContext(
        fighter, projection: camera.projection(aspect: aspect),
        showOcclusionCue: !view.hasSuffix("-no-cue"))
      frames += 1
      guard frames == 8 else { return }
      var record: [String: Any] = [
        "view": view,
        "token": UserDefaults.standard.string(forKey: "LauderHouseCaptureToken") ?? "",
        "baked": UserDefaults.standard.bool(forKey: "LauderHouseTextures"),
        "staticFixture": true, "ruleClock": ruleClock, "initialRuleClock": initialClock,
        "roofVisible": stage.environmentRoofVisible,
        "heroOccludedOutside": stage.heroOccludedOutside,
        "occlusionCueVisible": stage.heroOcclusionCueVisible,
        "cueFrame": stage.heroOcclusionCueFrame ?? "",
        "boundFrame": stage.spritePilot?.boundFrame?.id ?? "",
        "cameraPitch": WorldCamera.pitchDegrees, "projection": WorldCamera.projectionKind,
        "hero": [
          fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y,
        ],
      ]
      if let facts = HouseTexturePilot.textureFacts,
        let value = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(facts))
      {
        record["texture"] = value
      }
      let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("house-pilot-comparison.json")
      do {
        try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]).write(
          to: url, options: .atomic)
      } catch { assertionFailure("Cannot record house comparison: \(error)") }
    }
  }
#endif
