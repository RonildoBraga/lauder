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
    private let opponents: [DuelOpponent]
    private let shortcutOpen: Bool
    private let contactOpening: String?
    private var frames = 0

    init(view: String, stage: DuelStage, camera: WorldCamera, ruleClock: Float) throws {
      self.view = view
      initialClock = ruleClock
      let position: SIMD2<Float>
      let location: DuelLocation
      var guardPosition: SIMD2<Float>?
      var opening: String?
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
      case "door-contact-east":
        position = [2.65, -0.25]
        guardPosition = [1.93, -0.01]
        opening = "house-entrance"
        location = .init()
      case "door-retained-east":
        position = [2.42, 0.15]
        guardPosition = [1.35, 0.15]
        opening = "house-entrance"
        location = .init()
      case "door-contact-west":
        position = [-18.6, -4]
        guardPosition = [-17.85, -4.13]
        opening = "service-shortcut"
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
        position = DungeonLayout.suppliesPosition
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
      shortcutOpen = opening == "service-shortcut"
      contactOpening = opening
      opponents =
        guardPosition.map {
          var guardFighter = DuelFighter(
            position: $0, yaw: Movement.yaw(towards: position - $0), health: 100)
          guardFighter.doorwayExposed = baseView == "door-retained-east"
          return [DuelOpponent(id: 0, fighter: guardFighter)]
        } ?? []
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
          fighter, projection: projection, forceFullExterior: forceFullExterior,
          opponents: opponents, shortcutOpen: shortcutOpen)
      }
      frames += 1
      guard frames == 8 else { return }
      var record: [String: Any] = [
        "view": view,
        "token": UserDefaults.standard.string(forKey: "LauderHouseCaptureToken") ?? "",
        "baked": UserDefaults.standard.bool(forKey: "LauderHouseTextures"),
        "staticFixture": true, "ruleClock": ruleClock, "initialRuleClock": initialClock,
        "shortcutOpen": shortcutOpen,
        "roofVisible": fixture.map { $0.fullRoofCount > 0 } ?? stage.environmentRoofVisible,
        "cutLevels": fixture?.levels ?? stage.cutawayLevels,
        "interiorVisible": fixture?.interiorVisible ?? stage.interiorVisible,
        "fixtureKind": fixture?.kind.rawValue ?? "house",
        "fixtureControl": fixture?.control.rawValue ?? (forceFullExterior ? "closed" : "automatic"),
        "fixtureMaterialScope": stage.sceneSpritesEnabled
          ? "house-sprites" : fixture == nil ? "house-live-or-baked" : "live-lit-greybox",
        "sceneSpritesEnabled": stage.sceneSpritesEnabled,
        "houseSpritePieces": stage.houseSpritePieceCount,
        "houseSpriteRGBABytes": stage.houseSpriteRGBABytes,
        "validationErrors": fixture?.validationErrors ?? stage.sectionValidationErrors,
        "cameraPitch": WorldCamera.pitchDegrees, "projection": WorldCamera.projectionKind,
        "hero": [
          fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y,
        ],
      ]
      if let contactOpening {
        let shroud = stage.root.findEntity(
          named: "environment.section.house.opening.\(contactOpening).parent")
        let floor = stage.root.findEntity(named: "environment.doorstep.\(contactOpening)")
        let contactFacts: [String: Any] = [
          "name": contactOpening,
          "shroudEnabled": shroud?.isEnabledInHierarchy ?? false,
          "floorStripEnabled": floor?.isEnabledInHierarchy ?? false,
        ]
        record["contactOpening"] = contactFacts
        record["threats"] = opponents.compactMap { opponent -> [String: Any]? in
          let suffix = opponent.id == 0 ? "" : ".\(opponent.id)"
          guard let body = stage.root.findEntity(named: "duel.enemy\(suffix)") else { return nil }
          let position = body.position(relativeTo: stage.root)
          let bounds = body.visualBounds(relativeTo: stage.root)
          let policy = SectionCutaway.Body(at: position)
          return [
            "id": opponent.id,
            "rendering": stage.enemySpritePilots[opponent.id]?.isEnabled == true
              ? "sentry-sprites" : "existing-3D-guard",
            "frame": stage.enemySpritePilots[opponent.id]?.presentation?.frame ?? "",
            "boundFrame": stage.enemySpritePilots[opponent.id]?.presentation?.boundFrame ?? "",
            "pose": "static-idle",
            "bodyEnabled": body.isEnabledInHierarchy,
            "retainedExposure": opponent.fighter.doorwayExposed,
            "position": [position.x, position.y, position.z],
            "visualMinimum": [bounds.min.x, bounds.min.y, bounds.min.z],
            "visualMaximum": [bounds.max.x, bounds.max.y, bounds.max.z],
            "policyMinimum": [policy.minimum.x, policy.minimum.y, policy.minimum.z],
            "policyMaximum": [policy.maximum.x, policy.maximum.y, policy.maximum.z],
          ]
        }
      }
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
