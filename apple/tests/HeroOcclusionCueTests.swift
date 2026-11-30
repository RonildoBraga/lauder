#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct HeroOcclusionCueTests {
    @Test func cueSharesTheBoundAtlasAndProjectionWhileLeavingArchitectureOpaque() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = try #require(stage.spritePilot)
      var mesh: MeshResource?
      for sample in [("idle", 4, 0), ("run", 3, 6), ("slash", 0, 2), ("dodge", 7, 6)] {
        let frame = pilot.resources.atlas.frame(
          clip: sample.0, direction: sample.1, sample: sample.2)
        let fighter = DuelFighter(
          position: [-19.2, -5.5], yaw: frame.yawDegrees * .pi / 180, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: fighter.position,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 19.5 / 9)
        stage.presentSpriteFixtureContext(fighter, projection: projection, showOcclusionCue: true)
        #expect(
          stage.environmentRoofVisible && stage.heroOccludedOutside && stage.heroOcclusionCueVisible
        )
        #expect(stage.heroOcclusionCueFrame == frame.id && pilot.boundFrame?.id == frame.id)
        let cue = try #require(
          stage.root.findEntity(named: "hero.exterior-silhouette") as? ModelEntity)
        let model = try #require(cue.model)
        if let mesh { #expect(model.mesh === mesh) } else { mesh = model.mesh }
        let material = try #require(model.materials.first as? UnlitMaterial)
        #expect(!material.readsDepth && !material.writesDepth)
        #expect(material.blending == .opaque && material.opacityThreshold == 0.5)
        #expect(material.color.texture?.resource === pilot.resources.textures[frame.page])
        #expect(cue.components[DynamicLightShadowComponent.self]?.castsShadow == false)
        #expect(cue.components[ModelSortGroupComponent.self]?.order == 1)
        #expect(pilot.card.components[ModelSortGroupComponent.self]?.order == 2)
        let wall = try #require(stage.root.findEntity(named: "environment.wall-top.ground.7"))
        #expect(wall.isEnabledInHierarchy && wall.components[OpacityComponent.self] == nil)
        #expect(wall.components[ModelSortGroupComponent.self]?.order == 0)
        let buffers = SpriteMeshBuffers(model.mesh)
        #expect(buffers.positions.count == 4 && buffers.indices.count == 6)
        let origin = try #require(
          projection.screen(ofWorld: [fighter.position.x, 0, fighter.position.y]))
        let span = try #require(WorldCamera.orthographicHeight)
        for (point, uv) in zip(buffers.positions, buffers.uvs) {
          let screen = try #require(
            projection.screen(ofWorld: cue.convert(position: point, to: stage.root)))
          let pixel = SIMD2<Float>(uv.x * Float(frame.rect[2]), (1 - uv.y) * Float(frame.rect[3]))
          let expected =
            origin + (pixel - SIMD2(frame.pivot[0], frame.pivot[1]))
            / (pilot.resources.atlas.pixelsPerMetre * span * SIMD2(projection.aspect, 1))
          #expect(simd_distance(screen, expected) < 0.00001)
        }
      }
      stage.resetMotion()
      #expect(!stage.heroOcclusionCueVisible && stage.heroOcclusionCueFrame == nil)
      #expect(pilot.boundFrame == nil && pilot.card.components[ModelSortGroupComponent.self] == nil)
    }

    @Test func cueDisappearsForVisibleIndoorMissingAndReferenceViews() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = try #require(stage.spritePilot)
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 4, sample: 0)
      for (position, expected): (SIMD2<Float>, Bool) in [
        ([-19.2, -5.5], true), ([-1.5, -9.25], true), ([3.2, -3], false), ([-2, -1.5], false),
      ] {
        let fighter = DuelFighter(position: position, yaw: .pi / 4, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: position,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 1)
        stage.presentSpriteFixtureContext(fighter, projection: projection, showOcclusionCue: true)
        #expect(stage.heroOcclusionCueVisible == expected)
        if !expected { #expect(pilot.card.components[ModelSortGroupComponent.self] == nil) }
        pilot.root.isEnabled = false
        stage.presentSpriteFixtureContext(fighter, projection: projection, showOcclusionCue: true)
        #expect(!stage.heroOcclusionCueVisible)
        pilot.root.isEnabled = true
        stage.presentSpriteFixtureContext(fighter, projection: projection)
        #expect(!stage.heroOcclusionCueVisible, "Calibration/reference passes opt out of the cue")
      }
      pilot.fault = .missing
      let fighter = DuelFighter(position: [-19.2, -5.5], yaw: .pi / 4, health: 100)
      stage.presentSpriteFixture(fighter, frame: frame)
      let projection = CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: fighter.position,
        orthographicHeight: WorldCamera.orthographicHeight
      ).projection(aspect: 1)
      stage.presentSpriteFixtureContext(fighter, projection: projection, showOcclusionCue: true)
      #expect(!pilot.isEnabled && !stage.heroOcclusionCueVisible)
      pilot.fault = .stale
      let requested = pilot.resources.atlas.frame(clip: "run", direction: 6, sample: 6)
      stage.presentSpriteFixture(fighter, frame: requested)
      stage.presentSpriteFixtureContext(fighter, projection: projection, showOcclusionCue: true)
      #expect(pilot.boundFrame?.id == "idle.d6.s0")
      #expect(stage.heroOcclusionCueFrame == pilot.boundFrame?.id)
    }

    @Test func newlyCreatedModelsJoinSortingAndPreviousGroupsAreRestored() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = try #require(stage.spritePilot)
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 4, sample: 0)
      let fighter = DuelFighter(position: [-19.2, -5.5], yaw: .pi / 4, health: 100)
      stage.presentSpriteFixture(fighter, frame: frame)
      let cue = try HeroOcclusionCue(resources: pilot.resources)
      let wall = try #require(stage.root.findEntity(named: "environment.wall-top.ground.7"))
      let previous = ModelSortGroup(depthPass: nil)
      wall.components.set(ModelSortGroupComponent(group: previous, order: 7))
      let origin: SIMD3<Float> = [-19.2, 0, -5.5]
      cue.present(pilot, hero: origin, occluded: true, in: stage.root)
      let warning = ModelEntity(mesh: .generateBox(size: 1), materials: [])
      stage.root.addChild(warning)
      cue.present(pilot, hero: origin, occluded: true, in: stage.root, generation: 1)
      #expect(warning.components[ModelSortGroupComponent.self]?.order == 0)
      #expect(
        warning.components[ModelSortGroupComponent.self]?.group
          == cue.entity.components[ModelSortGroupComponent.self]?.group)
      cue.reset()
      #expect(warning.components[ModelSortGroupComponent.self] == nil)
      #expect(wall.components[ModelSortGroupComponent.self]?.group == previous)
      #expect(wall.components[ModelSortGroupComponent.self]?.order == 7)
    }
  }
#endif
