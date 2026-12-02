#if DEBUG
  import CryptoKit
  import Foundation
  import RealityKit
  import Testing

  @testable import Lauder

  @Suite(.serialized)
  @MainActor
  struct HouseLightingTests {
    private func source() throws -> [String: Any] {
      let url = try #require(Bundle.main.url(forResource: "house-lighting", withExtension: "json"))
      return try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }
    private func decode(_ value: [String: Any]) throws -> HouseLightingDefinition {
      try JSONDecoder().decode(
        HouseLightingDefinition.self,
        from: JSONSerialization.data(withJSONObject: value))
    }
    private func worldData() throws -> Data {
      try Data(
        contentsOf: #require(Bundle.main.url(forResource: "house-level", withExtension: "json")))
    }

    @Test func sourceContractRejectsStaleWorldIncompleteOwnersAndUnsafeGeometry() throws {
      let original = try source()
      let world = try worldData()
      try decode(original).validate(worldData: world)
      let mutations: [(inout [String: Any]) -> Void] = [
        { $0["worldSHA256"] = String(repeating: "0", count: 64) },
        { $0["camera"] = ["nativeExposure": 4] },
        { value in
          var parts = value["parts"] as! [[String: Any]]
          let owner = parts[0]["ownerNodeID"] as! String
          let scope = parts[0]["ownerScope"] as! String
          parts.removeAll {
            $0["ownerNodeID"] as? String == owner && $0["ownerScope"] as? String == scope
          }
          value["parts"] = parts
        },
        { value in
          var parts = value["parts"] as! [[String: Any]]
          parts[0]["indices"] = [0, 1, 100_000]
          value["parts"] = parts
        },
        { value in
          var parts = value["parts"] as! [[String: Any]]
          parts[0]["worldMatrix"] = [[1, 0, 0, 1], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
          value["parts"] = parts
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["zone"] = "outside"
          value["lights"] = lights
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["target"] = lights[0]["position"]
          value["lights"] = lights
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["shadow"] = ["enabled": false, "lightSize": 0.08]
          value["lights"] = lights
        },
        { value in
          var atlas = value["atlas"] as! [String: Any]
          atlas["file"] = "room-comparison-indirect.rgba16f"
          value["atlas"] = atlas
        },
      ]
      for mutation in mutations {
        var malformed = original
        mutation(&malformed)
        let definition = try decode(malformed)
        #expect(throws: (any Error).self) { try definition.validate(worldData: world) }
      }
    }

    @Test func eachActorUsesItsOwnResolvedFloorAndStairConnection() {
      var fighter = DuelFighter(position: [-2.5, -2], yaw: 0, health: 100)
      #expect(HouseLighting.zones(fighter: fighter, inside: false) == [.outside])
      #expect(HouseLighting.zones(fighter: fighter, inside: true) == [.ground])
      fighter.location.level = .cellar
      #expect(HouseLighting.zones(fighter: fighter, inside: true) == [.cellar])
      fighter.location.level = .upper
      #expect(HouseLighting.zones(fighter: fighter, inside: true) == [.upper])
      fighter.location.stair = 0
      #expect(
        HouseLighting.zones(fighter: fighter, inside: true)
          == Set(
            [DungeonLayout.stairs[0].from, DungeonLayout.stairs[0].to].map(
              HouseLightingDefinition.Zone.init)))
      // Being outside always takes precedence over an unrelated actor's level.
      #expect(HouseLighting.zones(fighter: fighter, inside: false) == [.outside])
    }

    @Test func indoorFillNeverTargetsStaticOrOutdoorLayersAndCuesAreUnlit() throws {
      for zone in HouseLightingDefinition.Zone.allCases {
        let layers = HouseLighting.actorLayers(zones: [zone])
        #expect(layers.contains(zone.layer))
        #expect(layers.contains(HouseLighting.actorFillLayer) == (zone != .outside))
        #expect(zone.layer != HouseLighting.actorFillLayer)
      }
      #expect(
        HouseLighting.actorLayers(zones: [.ground, .upper])
          == [
            HouseLightingDefinition.Zone.ground.layer, HouseLightingDefinition.Zone.upper.layer,
            HouseLighting.actorFillLayer,
          ])
      let stage = DuelStage()
      let ring = try #require(stage.root.findEntity(named: "duel.focus-ring"))
      #expect(ring.children.count == 16)
      for child in ring.children {
        let model = try #require(child as? ModelEntity)
        #expect(model.model?.materials.first is UnlitMaterial)
      }
      let cap = try #require(
        stage.root.findEntity(named: "environment.section.house.cap") as? ModelEntity)
      #expect(cap.model?.materials.first is UnlitMaterial)
    }

    @Test func sharedHDRReaderAcceptsOnlyTheTwoBoundedFamiliesAndChecksActualHalfValues() throws {
      let data = Data(repeating: 0, count: 2_097_152)
      func definition(file: String, bytes: Data) throws -> BakedIndirectTexture.Definition {
        try JSONDecoder().decode(
          BakedIndirectTexture.Definition.self,
          from: JSONSerialization.data(withJSONObject: [
            "file": file, "size": [512, 512], "format": "rgba16Float", "origin": "top-left",
            "colourSpace": "scene-linear", "uvOrigin": "bottom-left",
            "radianceBakedColorIncluded": true,
            "bytes": bytes.count,
            "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
          ]))
      }
      for file in ["house-indirect.rgba16f", "room-comparison-indirect.rgba16f"] {
        let meta = try definition(file: file, bytes: data)
        try meta.validate(file: file)
        try BakedIndirectTexture.validate(data, definition: meta)
        #expect(throws: (any Error).self) { try meta.validate(file: "../" + file) }
      }
      let meta = try definition(file: "house-indirect.rgba16f", bytes: data)
      let odd = Data([0])
      let malformedMeta = try definition(file: "house-indirect.rgba16f", bytes: odd)
      #expect(throws: (any Error).self) {
        try BakedIndirectTexture.validate(odd, definition: malformedMeta)
      }
      let unboundedFamily = try definition(file: "other.rgba16f", bytes: data)
      #expect(throws: (any Error).self) {
        try BakedIndirectTexture.validate(data, definition: unboundedFamily)
      }
      var malformed = data
      malformed[0] = 0x00
      malformed[1] = 0x7e  // Quiet NaN, with a matching hash: content validation must still fail.
      let matchingHash = try definition(file: "house-indirect.rgba16f", bytes: malformed)
      #expect(throws: (any Error).self) {
        try BakedIndirectTexture.validate(malformed, definition: matchingHash)
      }
      #expect(throws: (any Error).self) {
        try BakedIndirectTexture.validate(malformed, definition: meta)
      }
    }

    @Test func playableHousePreservesControlsAndBindsActorsIndependently() async throws {
      let stage = DuelStage()
      try await stage.enableHouseLighting()
      var run = DungeonRun()
      stage.present(run, deltaTime: 0)
      let keySun = try #require(
        stage.root.findEntity(named: "house-lighting.sun.key") as? DirectionalLight)
      let fillSun = try #require(
        stage.root.findEntity(named: "house-lighting.sun.fill") as? DirectionalLight)
      let actorFill = try #require(
        stage.root.findEntity(named: "house-lighting.actor-fill") as? DirectionalLight)
      #expect(keySun.components[DirectionalLightComponent.Shadow.self] != nil)
      #expect(fillSun.components[DirectionalLightComponent.Shadow.self] == nil)
      #expect(actorFill.components[DirectionalLightComponent.Shadow.self] == nil)
      #expect(actorFill.light.layers == [HouseLighting.actorFillLayer])
      #expect(actorFill.light.intensity == 300)
      let resource = try HouseLightingDefinition.load()
      for part in resource.parts {
        let model = try #require(stage.root.findEntity(named: part.id) as? ModelEntity)
        #expect(model.components[RenderLayerComponent.self]?.layers == [part.zone.layer])
      }
      #expect(stage.houseLightingEnabled)
      #expect(stage.houseLightingValidationErrors.isEmpty)
      #expect(!stage.sceneSpritesEnabled && !stage.houseTexturesEnabled)
      let snapshot = stage.houseLightingSnapshot
      let candles = try #require(snapshot["candles"] as? [[String: Any]])
      #expect(candles.count == 6)
      #expect(candles.filter { $0["shadow"] as? Bool == true }.count <= 2)
      let actors = try #require(snapshot["actors"] as? [[String: Any]])
      #expect(
        actors.contains { $0["id"] as? String == "hero" && $0["zones"] as? [String] == ["outside"] }
      )
      #expect(actors.allSatisfy { $0["layersValid"] as? Bool == true })
      func present(_ hero: DuelFighter, guard guardFighter: DuelFighter) throws {
        try stage.presentHouseTextureComparison(hero)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView,
          over: hero.position, orthographicHeight: WorldCamera.orthographicHeight,
          elevation: hero.location.elevation(at: hero.position)
        ).projection(aspect: 1)
        stage.presentSpriteFixtureContext(
          hero, projection: projection,
          opponents: [.init(id: 17, fighter: guardFighter)])
      }
      var guardFighter = DuelFighter(position: [-2.5, -2], yaw: 0, health: 100)
      try present(run.hero, guard: guardFighter)
      var splitActors = try #require(stage.houseLightingSnapshot["actors"] as? [[String: Any]])
      #expect(
        splitActors.contains {
          $0["id"] as? String == "hero" && $0["zones"] as? [String] == ["outside"]
        })
      #expect(
        splitActors.contains {
          $0["id"] as? String == "enemy.17" && $0["zones"] as? [String] == ["ground"]
        })
      var upperHero = DuelFighter(
        position: [-2.5, -2], location: .init(level: .upper), yaw: 0, health: 100)
      guardFighter.location.level = .cellar
      try present(upperHero, guard: guardFighter)
      splitActors = try #require(stage.houseLightingSnapshot["actors"] as? [[String: Any]])
      #expect(
        splitActors.contains {
          $0["id"] as? String == "hero" && $0["zones"] as? [String] == ["upper"]
        })
      #expect(
        splitActors.contains {
          $0["id"] as? String == "enemy.17" && $0["zones"] as? [String] == ["cellar"]
        })
      let changes = try #require(stage.houseLightingSnapshot["candleStateChanges"] as? Int)
      for _ in 0..<3 { try present(upperHero, guard: guardFighter) }
      #expect(stage.houseLightingSnapshot["candleStateChanges"] as? Int == changes)
      let floorLights = try #require(stage.houseLightingSnapshot["candles"] as? [[String: Any]])
      #expect(floorLights.filter { $0["enabled"] as? Bool == true }.count == 4)
      #expect(floorLights.allSatisfy { ($0["enabled"] as? Bool) == ($0["shadow"] as? Bool) })
      upperHero.location = .init(level: .ground, stair: 0)
      upperHero.position = (DungeonLayout.stairs[0].start + DungeonLayout.stairs[0].end) / 2
      try present(upperHero, guard: guardFighter)
      // Only the two newly relevant ground lamps change; upper/cellar maps stay intact.
      #expect(stage.houseLightingSnapshot["candleStateChanges"] as? Int == changes + 2)
      #expect(stage.houseLightingValidationErrors.isEmpty)
      let clock = run.simulation.elapsed
      run.step(.init(), deltaTime: 0.1)
      #expect(run.simulation.elapsed > clock)
      stage.setHouseLightingControls(sun: false, candles: false, blockers: false)
      let disabled = try #require(stage.houseLightingSnapshot["candles"] as? [[String: Any]])
      #expect(
        disabled.allSatisfy { $0["enabled"] as? Bool == false && $0["shadow"] as? Bool == false })
      #expect(stage.houseLightingValidationErrors.isEmpty)
      stage.setHouseLightingControls(sun: true, candles: true, blockers: true)
      stage.present(run, deltaTime: 0)
      #expect(stage.houseLightingValidationErrors.isEmpty)
    }
  }
#endif
