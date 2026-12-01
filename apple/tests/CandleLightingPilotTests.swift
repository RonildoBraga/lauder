#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct CandleLightingPilotTests {
    private func changed(_ edit: (inout [String: Any]) -> Void) throws -> CandlePilotDefinition {
      let url = try #require(Bundle.main.url(forResource: "candle-pilot", withExtension: "json"))
      var value = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      edit(&value)
      return try JSONDecoder().decode(
        CandlePilotDefinition.self,
        from: JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]))
    }

    @Test func candleSourceRejectsWrongRoomReferencesAndLeakingSources() throws {
      _ = try CandlePilotDefinition.load()
      let mutations: [(inout [String: Any]) -> Void] = [
        { $0["version"] = 2 },
        { $0["doorway"] = "missing" },
        { value in
          var room = value["room"] as! [String: Any]
          room["level"] = 1
          value["room"] = room
        },
        { value in
          var room = value["room"] as! [String: Any]
          var bounds = room["bounds"] as! [String: Any]
          var minimum = bounds["minimum"] as! [Double]
          minimum[1] = 0.1
          bounds["minimum"] = minimum
          room["bounds"] = bounds
          value["room"] = room
        },
        { value in
          value["doorway"] = "hall"
          var room = value["room"] as! [String: Any]
          var bounds = room["bounds"] as! [String: Any]
          var minimum = bounds["minimum"] as! [Double]
          // Keep the portal on a room edge, so this specifically tests the exterior link.
          minimum[0] = Double(
            WorldDefinition.shared.layout.doorways.first { $0.name == "hall" }!.centre[0])
          bounds["minimum"] = minimum
          room["bounds"] = bounds
          value["room"] = room
        },
        { value in
          var candles = value["candles"] as! [[String: Any]]
          candles[0]["position"] = [40, 1, 40]
          value["candles"] = candles
        },
        { value in
          var candles = value["candles"] as! [[String: Any]]
          candles[0]["energy"] = 0
          value["candles"] = candles
        },
        { value in
          var candles = value["candles"] as! [[String: Any]]
          candles[0]["radius"] = 11
          value["candles"] = candles
        },
      ]
      for edit in mutations {
        let value = try changed(edit)
        #expect(throws: SpriteAtlas.Failure.self) {
          try value.validate(world: WorldDefinition.shared)
        }
      }
    }

    @Test func sourceFaceClippingKeepsItsPlaneAndPreservesWinding() {
      let face: [SIMD3<Float>] = [[-2, 0, -2], [2, 0, -2], [2, 0, 2], [-2, 0, 2]]
      let clipped = CandleLightingPilot.clip(face, low: [-1, -1, -1], high: [1, 1, 1])
      #expect(clipped.count == 4)
      #expect(clipped.allSatisfy { $0.y == 0 && abs($0.x) <= 1 && abs($0.z) <= 1 })
      let normal = simd_cross(clipped[1] - clipped[0], clipped[2] - clipped[0])
      #expect(normal.y < 0)
      #expect(CandleLightingPilot.clip(face, low: [4, -1, 4], high: [5, 1, 5]).isEmpty)
    }

    @Test func neutralAtlasRejectsOverflowingRectanglesAndShiftedGroundPivots() throws {
      let url = try #require(
        Bundle.main.url(forResource: "candle-pilot-atlas", withExtension: "json"))
      let source = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      for field in ["rect", "crop", "pivot"] {
        var value = source
        var actors = value["actors"] as! [String: [[String: Any]]]
        var frames = actors["hero"]!
        if field == "pivot" {
          var pivot = frames[0][field] as! [Double]
          pivot[0] += 1
          frames[0][field] = pivot
        } else {
          var rectangle = frames[0][field] as! [Int]
          rectangle[0] = Int.max
          frames[0][field] = rectangle
        }
        actors["hero"] = frames
        value["actors"] = actors
        let atlas = try JSONDecoder().decode(
          CandlePilotAtlas.self, from: JSONSerialization.data(withJSONObject: value))
        #expect(throws: SpriteAtlas.Failure.self) { try atlas.validate() }
      }
    }

    @Test func opposingActorsAndLightsUseIndependentActualRenderLayers() async throws {
      let stage = DuelStage()
      let owner = Entity()
      let pilot = try await CandleLightingPilot(
        view: "opposite", token: "test",
        stage: stage, camera: WorldCamera(), owner: owner, ruleClock: 0)
      #expect(pilot.unsupportedReasons.isEmpty == pilot.filteringSupported)
      if !pilot.filteringSupported {
        #expect(pilot.label.contains("Light filtering unsupported on this GPU"))
        #expect(pilot.label.contains("diagnostic only"))
      }
      let hero = try #require(
        pilot.root.findEntity(named: "candle-pilot.hero.colour") as? ModelEntity)
      let guardActor = try #require(
        pilot.root.findEntity(named: "candle-pilot.sentry.colour") as? ModelEntity)
      #expect(hero.components[RenderLayerComponent.self]?.layers == [CandleLightingPilot.inside])
      #expect(
        guardActor.components[RenderLayerComponent.self]?.layers == [CandleLightingPilot.outside])
      #expect(hero.model?.materials.first is PhysicallyBasedMaterial)
      #expect(guardActor.model?.materials.first is PhysicallyBasedMaterial)
      #expect(!stage.root.isEnabled && pilot.root.parent === owner)
      let key = try #require(
        pilot.root.findEntity(named: "candle-pilot.sun.key") as? DirectionalLight)
      let candle = try #require(pilot.root.findEntity(named: "lighting.candle.0") as? PointLight)
      #expect(key.light.layers == [CandleLightingPilot.outside])
      #expect(candle.light.layers == [CandleLightingPilot.inside])
    }

    @Test func upperControlExcludesRoomCandlesAndWhiteFlashKeepsItsOwnBinding() async throws {
      for view in ["guard-upper", "flash"] {
        let pilot = try await CandleLightingPilot(
          view: view, token: "test", stage: DuelStage(),
          camera: WorldCamera(), owner: Entity(), ruleClock: 0)
        let guardActor = try #require(
          pilot.root.findEntity(named: "candle-pilot.sentry.colour") as? ModelEntity)
        let flash = try #require(
          pilot.root.findEntity(named: "candle-pilot.sentry.white-flash") as? ModelEntity)
        if view == "guard-upper" {
          #expect(
            guardActor.components[RenderLayerComponent.self]?.layers == [CandleLightingPilot.upper])
        } else {
          #expect(!guardActor.isEnabled && flash.isEnabled)
          let material = try #require(flash.model?.materials.first as? UnlitMaterial)
          #expect(material.opacityThreshold == 0.5 && material.readsDepth && material.writesDepth)
          #expect(material.color.texture?.swizzle.alpha == .alpha)
        }
      }
    }

    @Test func candleCounterfactualPreservesOverlappingSourceMarkers() async throws {
      let pilot = try await CandleLightingPilot(
        view: "inside-no-candles", token: "test", stage: DuelStage(),
        camera: WorldCamera(), owner: Entity(), ruleClock: 0)
      for index in 0..<2 {
        let name = "lighting.candle.\(index)"
        let light = try #require(pilot.root.findEntity(named: name) as? PointLight)
        let marker = try #require(pilot.root.findEntity(named: name + ".source-marker"))
        #expect(!light.isEnabled)
        #expect(marker.isEnabled && marker.position == light.position)
      }
    }

    @Test func invalidPilotViewUsesExistingFailureGuidance() async throws {
      let name = "candle-test-" + UUID().uuidString
      let defaults = try #require(UserDefaults(suiteName: name))
      defer { defaults.removePersistentDomain(forName: name) }
      defaults.set(true, forKey: "LauderCandlePilot")
      defaults.set("missing-view", forKey: "LauderCandleView")
      let world = GameWorld()
      await world.prepareSpritePilot(defaults: defaults)
      #expect(world.spriteFailure == Game.assetFailureMessage)
      #expect(world.lightingComparisonLabel == nil && !world.isActive)
    }
  }
#endif
