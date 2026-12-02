#if DEBUG
  import CryptoKit
  import Foundation
  import Observation
  import RealityKit
  import Synchronization
  import Testing

  @testable import Lauder

  @Suite(.serialized)
  @MainActor
  struct RoomLightingComparisonTests {
    private func source() -> [String: Any] {
      [
        "version": 1, "id": "room-lighting-comparison",
        "camera": [
          "target": [0, 0.85, 0], "span": 9, "pitch": 35, "yaw": 45, "nativeExposure": 2,
        ],
        "actor": ["position": [-0.2, 0, 0.3], "direction": 4],
        "meshes": [
          [
            "id": "floor", "positions": [[0, 0, 0], [1, 0, 0], [0, 0, 1]],
            "normals": [[0, 1, 0], [0, 1, 0], [0, 1, 0]],
            "uvs": [[0, 0], [1, 0], [0, 1]], "indices": [0, 2, 1],
            "colour": [0.4, 0.3, 0.2], "roughness": 1, "metallic": 0, "visible": true,
          ]
        ],
        "lights": [
          [
            "id": "hearth", "type": "spot", "position": [-2.4, 1.15, -1.8],
            "target": [0.6, 0.2, 1.2], "colour": [1, 0.6, 0.2], "intensity": 900,
            "radius": 7, "innerAngleDegrees": 65, "outerAngleDegrees": 110,
            "blenderEnergyWatts": 30, "shadow": ["enabled": true, "lightSize": 0.08],
          ]
        ],
        "indirect": [
          "file": "room-comparison-indirect.rgba16f", "size": [512, 512],
          "format": "rgba16Float", "origin": "top-left", "colourSpace": "scene-linear",
          "uvOrigin": "bottom-left", "radianceBakedColorIncluded": true, "bytes": 2_097_152,
          "sha256": String(repeating: "0", count: 64),
        ],
      ]
    }

    private func decode(_ value: [String: Any]) throws -> RoomLightingDefinition {
      try JSONDecoder().decode(
        RoomLightingDefinition.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func verifyImageLightingIsolation(_ fixture: Entity) throws {
      let source = try #require(fixture.findEntity(named: "room-comparison.image-light.none"))
      #expect(
        source.components[ImageBasedLightComponent.self] == ImageBasedLightComponent(source: .none))
      #expect(
        fixture.components[EnvironmentLightingConfigurationComponent.self]?
          .environmentLightingWeight
          == 0)
      var pending = [fixture]
      var models: [ModelEntity] = []
      while let entity = pending.popLast() {
        if let model = entity as? ModelEntity { models.append(model) }
        pending.append(contentsOf: entity.children)
      }
      #expect(!models.isEmpty)
      for model in models {
        #expect(
          model.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === source)
        // All render models inherit the fixture's zero probe weight without a local override.
        #expect(model.components[EnvironmentLightingConfigurationComponent.self] == nil)
      }
    }

    @Test func exportedRoomContractRejectsUnsafeBuffersAndAmbiguousLighting() throws {
      try decode(source()).validate()
      let mutations: [(inout [String: Any]) -> Void] = [
        { $0["version"] = 2 },
        {
          $0["camera"] = [
            "target": [0, 0.85, 0], "span": 10, "pitch": 35, "yaw": 45, "nativeExposure": 2,
          ]
        },
        {
          $0["camera"] = [
            "target": [0, 0.85, 0], "span": 9, "pitch": 35, "yaw": 45, "nativeExposure": 5,
          ]
        },
        { $0["actor"] = ["position": [0, 0, 0], "direction": 8] },
        { value in
          var meshes = value["meshes"] as! [[String: Any]]
          meshes[0]["indices"] = [0, 1, 3]
          value["meshes"] = meshes
        },
        { value in
          var meshes = value["meshes"] as! [[String: Any]]
          meshes[0]["normals"] = [[0, 1, 0]]
          value["meshes"] = meshes
        },
        { value in
          var meshes = value["meshes"] as! [[String: Any]]
          meshes[0]["normals"] = [[0, 2, 0], [0, 1, 0], [0, 1, 0]]
          value["meshes"] = meshes
        },
        { value in
          var meshes = value["meshes"] as! [[String: Any]]
          meshes[0]["uvs"] = [[0, 0], [1.1, 0], [0, 1]]
          value["meshes"] = meshes
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["position"] = lights[0]["target"]
          value["lights"] = lights
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["innerAngleDegrees"] = 120
          value["lights"] = lights
        },
        { value in
          var lights = value["lights"] as! [[String: Any]]
          lights[0]["intensity"] = 40_001
          value["lights"] = lights
        },
        { value in
          var map = value["indirect"] as! [String: Any]
          map["radianceBakedColorIncluded"] = false
          value["indirect"] = map
        },
        { value in
          var map = value["indirect"] as! [String: Any]
          map["origin"] = "bottom-left"
          value["indirect"] = map
        },
      ]
      for edit in mutations {
        var value = source()
        edit(&value)
        let definition = try decode(value)
        #expect(throws: SpriteAtlas.Failure.self) { try definition.validate() }
      }
    }

    private func indirect(_ data: Data) throws -> RoomLightingDefinition.Indirect {
      var value = source()
      var map = value["indirect"] as! [String: Any]
      map["sha256"] = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      value["indirect"] = map
      return try decode(value).indirect
    }

    @Test func hdrUploadRejectsTruncatedChangedAndInvalidHalfFloatPayloads() throws {
      let black = Data(repeating: 0, count: 2_097_152)
      let definition = try indirect(black)
      try RoomLightingComparison.validateIndirect(black, definition: definition)
      #expect(throws: SpriteAtlas.Failure.self) {
        try RoomLightingComparison.validateIndirect(black.dropLast(), definition: definition)
      }
      for bits: UInt16 in [0x7C00, 0x7E00, 0xBC00] {
        var changed = black
        changed[0] = UInt8(truncatingIfNeeded: bits)
        changed[1] = UInt8(truncatingIfNeeded: bits >> 8)
        #expect(throws: SpriteAtlas.Failure.self) {
          try RoomLightingComparison.validateIndirect(changed, definition: definition)
        }
        let matchingHash = try indirect(changed)
        #expect(throws: SpriteAtlas.Failure.self) {
          try RoomLightingComparison.validateIndirect(changed, definition: matchingHash)
        }
      }
    }

    @Test func bundledRoomAndHdrPayloadKeepTheirExportedContract() throws {
      let definition = try RoomLightingDefinition.load()
      let url = try #require(
        Bundle.main.url(forResource: "room-comparison-indirect", withExtension: "rgba16f"))
      try RoomLightingComparison.validateIndirect(
        Data(contentsOf: url), definition: definition.indirect)
      #expect(definition.meshes.contains { !$0.visible })
      #expect(definition.lights.contains { $0.shadow.enabled })
    }

    @Test func invalidRoomViewStopsGameplayAndReportsItsFailure() async throws {
      let name = "room-failure-test-" + UUID().uuidString
      let defaults = try #require(UserDefaults(suiteName: name))
      defer { defaults.removePersistentDomain(forName: name) }
      defaults.set("missing-view", forKey: "LauderRoomLightingView")
      let world = GameWorld()
      defer { world.stop() }
      let position = world.run.hero.position
      let elapsed = world.simulation.elapsed
      await world.prepareSpritePilot(defaults: defaults)
      #expect(world.spriteFailure?.hasPrefix("Room lighting comparison failed:") == true)
      #expect(world.lightingComparisonLabel == nil && !world.isSpriteCapture && !world.isActive)
      world.controls.setActive(true)
      world.update(raw: .init(), deltaTime: 1 / 60)
      world.update(raw: .init(right: true, keyboardAttack: true), deltaTime: 1)
      world.step(deltaTime: 1)
      #expect(world.run.hero.position == position && world.simulation.elapsed == elapsed)
    }

    @Test func roomComparisonHidesOrdinaryStageAndIgnoresGameplayCommands() async throws {
      let name = "room-success-test-" + UUID().uuidString
      let defaults = try #require(UserDefaults(suiteName: name))
      defer { defaults.removePersistentDomain(forName: name) }
      defaults.set("mesh", forKey: "LauderRoomLightingView")
      let world = GameWorld()
      defer { world.stop() }
      let invalidations = Mutex(0)
      let initial = withObservationTracking {
        (world.isSpriteCapture, world.lightingComparisonLabel)
      } onChange: {
        invalidations.withLock { $0 += 1 }
      }
      #expect(!initial.0 && initial.1 == nil)
      await world.prepareSpritePilot(defaults: defaults)
      #expect(invalidations.withLock { $0 } == 1)
      #expect(world.spriteFailure == nil && world.isSpriteCapture && world.isPaused)
      #expect(world.lightingComparisonLabel?.contains("Static visual comparison") == true)
      let stage = try #require(world.root.findEntity(named: "duel.stage"))
      let fixture = try #require(world.root.findEntity(named: "room-lighting-comparison"))
      #expect(!stage.isEnabled && fixture.isEnabledInHierarchy)
      #expect(fixture.findEntity(named: "room-comparison.actor") != nil)
      try verifyImageLightingIsolation(fixture)
      let source = try RoomLightingDefinition.load()
      let camera = try #require(world.root.findEntity(named: "duel.camera"))
      #expect(
        camera.components[ToneMappingComponent.self]?.exposure == source.camera.nativeExposure)
      for authored in source.lights {
        let light = try #require(fixture.findEntity(named: authored.id) as? SpotLight)
        #expect(light.light.intensity == authored.intensity)
        #expect(
          (light.components[SpotLightComponent.Shadow.self] != nil) == authored.shadow.enabled)
      }
      let elapsed = world.simulation.elapsed
      let position = world.run.hero.position
      let projection = world.projection(aspect: 16 / 9)
      world.controls.setActive(true)
      for _ in 0..<3 {
        world.update(raw: .init(), deltaTime: 1 / 60)
        world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
        world.update(raw: .init(right: true, keyboardAttack: true), deltaTime: 1)
        world.update(with: .init(restartPressed: true), sampledIn: .paused, deltaTime: 1 / 60)
        world.step(deltaTime: 1)
      }
      #expect(world.run.hero.position == position && world.simulation.elapsed == elapsed)
      #expect(world.run.hero.action == nil && world.isPaused && world.retries == 0)
      #expect(!stage.isEnabled && world.projection(aspect: 16 / 9).eye == projection.eye)
    }

    @Test func spriteControlBindsNoImageLightAndReallyRemovesShadowComponents() async throws {
      let comparison = try await RoomLightingComparison(
        view: "sprite-no-shadows", token: "test", stage: DuelStage(), camera: WorldCamera(),
        owner: Entity())
      try verifyImageLightingIsolation(comparison.root)
      for authored in comparison.definition.lights {
        let light = try #require(comparison.root.findEntity(named: authored.id) as? SpotLight)
        // HasSpotLight.shadow may return a default value even when no component is stored.
        #expect(light.components[SpotLightComponent.Shadow.self] == nil)
      }
    }
  }
#endif
