#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct SpritePresentationTests {
    @Test func anAcceptedDodgeCannotKeepThePriorSlashPicture() async throws {
      let stage = DuelStage(style: .held)
      try await stage.enableSpritePilot()
      var simulation = DuelSimulation(enemyEnabled: false)
      simulation.step(DuelCommand(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
      #expect(simulation.hero.action?.kind == .slash)
      stage.present(simulation, deltaTime: DuelSimulation.fixedStep)
      #expect(stage.spriteEnabled && stage.spriteUnsupported.isEmpty)
      #expect(stage.spritePresentation?.boundFrame.hasPrefix("slash.") == true)
      for _ in 0..<100 {
        simulation.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      }
      simulation.step(DuelCommand(dodgePressed: true), deltaTime: DuelSimulation.fixedStep)
      #expect(simulation.hero.action?.kind == .dodge)
      stage.present(simulation, deltaTime: DuelSimulation.fixedStep)
      #expect(stage.spriteEnabled && stage.spriteUnsupported.isEmpty)
      #expect(stage.spritePresentation?.requestedClip == "dodge")
      #expect(stage.spritePresentation?.boundFrame.hasPrefix("dodge.") == true)
      #expect(stage.spritePresentation?.enabledCardEntities == 1)
      #expect(stage.root.findEntity(named: "hero.drawn-facing")?.isEnabled == false)
    }

    @Test func overlappingPreparationCannotAttachDuplicateCards() async throws {
      let stage = DuelStage(style: .continuous)
      async let first: Void = stage.enableSpritePilot()
      async let second: Void = stage.enableSpritePilot()
      _ = try await (first, second)
      let body = try #require(stage.root.findEntity(named: "duel.hero"))
      #expect(body.children.filter { $0.name == "hero.sprite-pilot" }.count == 1)
    }

    @Test func loadedPagesAreSharedAndHaveActualUncompressedNoMipFacts() async throws {
      let a = try await SpritePilot.shared()
      let b = try await SpritePilot.shared()
      #expect(a === b && a.textures.count == a.atlas.pages.count)
      #expect(Set(a.textures.map(ObjectIdentifier.init)).count == a.atlas.pages.count)
      #expect(a.meshes.count == 416 && Set(a.meshes.values.map(ObjectIdentifier.init)).count == 416)
      #expect(
        a.facts.allSatisfy { $0.mipmapLevelCount == 1 && $0.depth == 1 && $0.arrayLength == 1 })
      #expect(a.facts.compactMap(\.logicalTexelBytes).reduce(0, +) == a.atlas.rgba8BaseBytes)
    }

    @Test func alphaThenContextRestoresAnIndependentColourMaterialWithTheSamePage() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      for index in pilot.resources.textures.indices {
        let normal = try #require(pilot.resources.materials[index].color.texture)
        let flash = try #require(pilot.resources.flashes[index].color.texture)
        #expect(normal.resource === flash.resource)
        #expect(
          normal.swizzle.red == .red && normal.swizzle.green == .green
            && normal.swizzle.blue == .blue)
        #expect(
          flash.swizzle.red == .one && flash.swizzle.green == .one && flash.swizzle.blue == .one)
        #expect(normal.swizzle.alpha == .alpha && flash.swizzle.alpha == .alpha)
      }
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 0, sample: 0)
      let fighter = DuelFighter(position: .zero, yaw: -3 * .pi / 4, health: 100)
      let initialColourEntity = pilot.card
      let cachedEntities = Set(pilot.root.children.map(ObjectIdentifier.init))
      #expect(cachedEntities.count == 2)
      pilot.maskOnly = true
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.card !== initialColourEntity)
      let silhouette = try #require(pilot.card.model?.materials.first as? UnlitMaterial)
      #expect(silhouette.color.texture?.swizzle.red == .one)
      #expect(pilot.presentation?.whiteSilhouette == true)
      #expect(pilot.presentation?.enabledCardEntities == 1)
      pilot.maskOnly = false
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.card === initialColourEntity)
      let coloured = try #require(pilot.card.model?.materials.first as? UnlitMaterial)
      #expect(coloured.color.texture?.swizzle.red == .red)
      #expect(coloured.color.texture?.swizzle.green == .green)
      #expect(coloured.color.texture?.swizzle.blue == .blue)
      #expect(pilot.presentation?.whiteSilhouette == false)
      #expect(pilot.presentation?.uniqueTextureResources == pilot.resources.atlas.pages.count)
      #expect(pilot.presentation?.cachedCardEntities == 2)
      #expect(pilot.presentation?.enabledCardEntities == 1)
      #expect(Set(pilot.root.children.map(ObjectIdentifier.init)) == cachedEntities)
      pilot.fault = .missing
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.presentation?.enabledCardEntities == 0)
      #expect(Set(pilot.root.children.map(ObjectIdentifier.init)) == cachedEntities)
    }

    @Test func actualStageEquipmentAndFittedSocketsMatchAllCapturedSamples() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let atlas = stage.spritePilot!.resources.atlas
      for frame in atlas.frames {
        let fighter = DuelFighter(
          position: [-3, -1.5],
          yaw: frame.yawDegrees * .pi / 180, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        let actual = stage.spriteReferenceLandmarks()
        let ground = try #require(actual["ground"])
        for (name, expected) in frame.landmarks {
          let point = try #require(actual[name], "missing actual Stage landmark \(name)")
          let target = ground + SIMD3<Float>(expected[0], expected[1], expected[2])
          #expect(
            simd_distance(point, target) < 0.0003,
            "matched-sample copied assembly drift at \(frame.id) / \(name): \(point - target)")
        }
        // This remains a 3D reference hand-fit measurement, not a pixel/contact acceptance gate.
        #expect(stage.heroPresentation.rightGripGap < 0.001)
      }
    }

    @Test func capturedDepthSurfacesKeepTheActualGroundAcrossEveryCanvasAndStorey() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      for level in DungeonLayout.Level.allCases {
        for frame in pilot.resources.atlas.frames where frame.sample == 0 {
          let position: SIMD2<Float> = level == .cellar ? [-12.5, -4] : [-3, -1.5]
          let fighter = DuelFighter(
            position: position, location: DuelLocation(level: level),
            yaw: frame.yawDegrees * .pi / 180, health: 100)
          stage.presentSpriteFixture(fighter, frame: frame)
          let actual = pilot.root.convert(position: .zero, to: stage.root)
          let expected = SIMD3<Float>(position.x, DungeonLayout.level(level).elevation, position.y)
          #expect(simd_distance(actual, expected) < 0.00001)
          #expect(pilot.card.position == .zero && pilot.card.scale == SIMD3<Float>(repeating: 1))
          let forward = pilot.card.orientation(relativeTo: stage.root).act([0, 0, 1])
          #expect(simd_distance(forward, SIMD3<Float>(0, 0, 1)) < 0.00001)
          let report = pilot.meshReport(relativeTo: stage.root)
          #expect(report.positions.count == 504 && report.indices.count == 756)
          for index in report.positions.indices {
            let local = report.positions[index]
            let world = report.worldPositions[index]
            let point = SIMD3<Float>(local[0], local[1], local[2]) + expected
            #expect(simd_distance(point, SIMD3<Float>(world[0], world[1], world[2])) < 0.00001)
          }
        }
      }
    }

    @Test func aFrozenFrameDoesNotRebuildItsMeshOrMaterialParameters() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 3, sample: 0)
      let fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      stage.presentSpriteFixture(fighter, frame: frame)
      let revision = pilot.revision
      let mesh = pilot.card.model!.mesh
      for _ in 0..<30 { stage.presentSpriteFixture(fighter, frame: frame) }
      #expect(pilot.revision == revision && pilot.card.model!.mesh === mesh)
      #expect(stage.root.findEntity(named: "hero.drawn-facing")?.isEnabled == false)
      #expect(stage.root.findEntity(named: "hero.weapon")?.isEnabled == false)
      #expect(stage.root.findEntity(named: "hero.shield")?.isEnabled == false)
    }

    @Test func negativeBindingsAreActualAndNeverReportedAsTheRequestedPicture() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frame(clip: "slash", direction: 2, sample: 6)
      let fighter = DuelFighter(position: .zero, yaw: -.pi / 4, health: 100)
      pilot.fault = .stale
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.presentation?.frame == frame.id)
      #expect(pilot.presentation?.boundFrame == "idle.d2.s0")
      pilot.fault = .none
      stage.presentSpriteFixture(fighter, frame: frame)
      let normal = pilot.meshReport(relativeTo: stage.root)
      #expect(pilot.presentation?.meshFrame == frame.id)
      pilot.fault = .flipped
      stage.presentSpriteFixture(fighter, frame: frame)
      let reflected = pilot.meshReport(relativeTo: stage.root)
      #expect(reflected.positions == normal.positions && reflected.indices == normal.indices)
      #expect(reflected.sha256 != normal.sha256)
      for index in normal.rawUVs.indices {
        #expect(abs(normal.rawUVs[index][0] - reflected.rawUVs[index][0]) < 0.00001)
        #expect(abs(normal.rawUVs[index][1] + reflected.rawUVs[index][1] - 1) < 0.00001)
      }
      #expect(pilot.presentation?.meshSHA256 == reflected.sha256)
      pilot.fault = .flat
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.presentation?.geometryMode == "flat-card-control")
      #expect(pilot.presentation?.meshFrame == "flat-control")
      #expect(pilot.meshReport(relativeTo: stage.root).positions.count == 4)
      pilot.fault = .stale
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.card.model!.mesh === pilot.resources.meshes["idle.d2.s0"])
      #expect(pilot.presentation?.boundFrame == "idle.d2.s0")
      #expect(pilot.presentation?.meshFrame == "idle.d2.s0")
      pilot.fault = .missing
      stage.presentSpriteFixture(fighter, frame: frame)
      #expect(pilot.presentation?.enabled == false && !pilot.card.isEnabledInHierarchy)
    }

    @Test func isolatedReferenceCaptureKeepsItsTwoAuthoredLights() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let lights = stage.root.children.filter {
        $0.components[DirectionalLightComponent.self] != nil
      }
      #expect(lights.count == 2)
      for light in lights { #expect(light.isEnabled) }
      stage.setSpriteFixtureVisibility(environmentVisible: false, cardVisible: false)
      stage.showSpriteFixtureReference(true)
      for light in lights { #expect(light.isEnabled) }
      #expect(stage.root.findEntity(named: "hero.drawn-facing")?.isEnabled == true)
      #expect(stage.root.findEntity(named: "hero.weapon")?.isEnabled == true)
    }
  }
#endif
