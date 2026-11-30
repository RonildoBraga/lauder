#if DEBUG
  import Foundation
  import simd

  /// Labelled static comparison, separate from the ordinary input-driven gameplay routes.
  @MainActor
  final class HouseTextureComparison {
    private let view: String
    private let fighter: DuelFighter
    private let initialClock: Float
    private let fixture: CutawayFixture?
    private let forceFullExterior: Bool
    private var frames = 0

    init(view: String, stage: DuelStage, camera: WorldCamera, ruleClock: Float) throws {
      self.view = view
      initialClock = ruleClock
      let position: SIMD2<Float>
      let location: DuelLocation
      var baseView = view
      let control: CutawayFixture.Control
      if baseView.hasSuffix("-closed") {
        baseView = String(baseView.dropLast(7))
        control = .closed
      } else if baseView.hasSuffix("-base") {
        baseView = String(baseView.dropLast(5))
        control = .base
      } else {
        control = .automatic
      }
      let uniformCap = baseView.hasSuffix("-uniform")
      if uniformCap { baseView = String(baseView.dropLast(8)) }
      forceFullExterior = control == .closed
      switch baseView {
      case "workshop":
        position = [-2.5, -2]
        location = .init()
      case "entrance":
        position = [3.5, 1.5]
        location = .init()
      case "door-clear":
        position = [2.45, 0.75]
        location = .init()
      case "door-body":
        position = [2.3, 0.75]
        location = .init()
      case "door-threshold":
        position = [2.15, 0.75]
        location = .init()
      case "door-entered":
        position = [2.04, 0.75]
        location = .init()
      case "door-jamb":
        position = [2.3, 1.65]
        location = .init()
      case "outside-east":
        position = [3.2, -3]
        location = .init()
      case "outside-west":
        position = [-19.2, -5.5]
        location = .init()
      case "outside-north":
        position = [-8, -8.2]
        location = .init()
      case "outside-south":
        position = [-8, 3.2]
        location = .init()
      case "outside-corner":
        position = [-1.5, -9.25]
        location = .init()
      case "outside-near":
        position = [-8, -7.7]
        location = .init()
      case "outside-far":
        position = [-8, -11.4]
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
      case "tall-clear":
        position = [3, 3]
        location = .init()
      case "tall-behind":
        position = [-4, -4]
        location = .init()
      case "tall-near":
        position = [-2.7, -2.7]
        location = .init()
      case "tall-far":
        position = [-9, -9]
        location = .init()
      case "passage-near":
        position = [0, 0]
        location = .init()
      case "passage-clear":
        position = [0, 5]
        location = .init()
      case "passage-far":
        position = [0, -6]
        location = .init()
      default: throw SpriteAtlas.Failure.invalid("unknown house comparison view")
      }
      let kind: CutawayFixture.Kind? =
        baseView.hasPrefix("tall-") ? .tall : baseView.hasPrefix("passage-") ? .passage : nil
      fixture = kind.map { CutawayFixture(kind: $0, control: control, uniformCap: uniformCap) }
      fighter = DuelFighter(position: position, location: location, yaw: .pi / 4, health: 100)
      try stage.presentHouseTextureComparison(fighter)
      if let fixture {
        stage.setSpriteFixtureVisibility(environmentVisible: false, cardVisible: true)
        stage.root.addChild(fixture.root)
      }
      camera.reset(
        hero: position, enemy: position, isFocused: false,
        heroElevation: location.elevation(at: position))
    }

    func tick(stage: DuelStage, camera: WorldCamera, aspect: Float, ruleClock: Float) {
      precondition(ruleClock == initialClock, "A static house comparison cannot advance gameplay")
      let projection = camera.projection(aspect: aspect)
      if let fixture {
        fixture.present(
          hero: [fighter.position.x, 0, fighter.position.y], projection: projection, deltaTime: 0)
      } else {
        stage.presentSpriteFixtureContext(
          fighter, projection: projection, forceFullExterior: forceFullExterior)
      }
      frames += 1
      guard frames == 8 else { return }
      var record: [String: Any] = [
        "view": view,
        "token": UserDefaults.standard.string(forKey: "LauderHouseCaptureToken") ?? "",
        "baked": UserDefaults.standard.bool(forKey: "LauderHouseTextures"),
        "staticFixture": true, "ruleClock": ruleClock, "initialRuleClock": initialClock,
        "roofVisible": fixture.map { $0.fullRoofCount > 0 } ?? stage.environmentRoofVisible,
        "cutLevels": fixture?.levels ?? stage.cutawayLevels,
        "interiorVisible": fixture?.interiorVisible ?? stage.interiorVisible,
        "fixtureKind": fixture?.kind.rawValue ?? "house",
        "fixtureControl": fixture?.control.rawValue ?? (forceFullExterior ? "closed" : "automatic"),
        "fixtureMaterialScope": fixture == nil ? "house-live-or-baked" : "live-lit-greybox",
        "validationErrors": fixture?.validationErrors ?? stage.sectionValidationErrors,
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
