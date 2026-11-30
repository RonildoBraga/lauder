#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct SpriteBoundsTests {
    @Test func equipmentAloneDoesNotEraseAnExteriorWall() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 4, sample: 0)
      for (position, index): (SIMD2<Float>, Int) in [([3.2, -3], 6), ([-8, 3.2], 5)] {
        let fighter = DuelFighter(position: position, yaw: .pi / 4, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        let points = pilot.visualPoints(relativeTo: stage.root)
        let wall = DungeonLayout.groundWalls[index]
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: position,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 19.5 / 9)
        // The blade really penetrates the wall. Let depth hide it rather than exposing the room.
        #expect(
          EnvironmentVisibility.obstructs(
            minimum: [wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y],
            maximum: [wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y],
            points: points, projection: projection))
        let body = pilot.bodyPoints(relativeTo: stage.root)
        #expect(!body.isEmpty && body.count < points.count)
        #expect(
          !EnvironmentVisibility.obstructs(
            minimum: [wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y],
            maximum: [wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y],
            points: body, projection: projection))
        stage.presentSpriteFixtureContext(fighter, projection: projection)
        let top = try #require(
          stage.root.findEntity(named: "environment.wall-top.ground.\(index)"))
        #expect(top.isEnabledInHierarchy)
      }
    }

    @Test func nearbyExteriorWallsMustActuallyObstructTheSpriteToDisappear() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frame(clip: "idle", direction: 0, sample: 0)
      let cases: [(SIMD2<Float>, Int)] = [
        ([3.2, -3], 1), ([-19.2, -5.5], 0), ([-8, -8.2], 2), ([-8, 3.2], 3),
        ([2.7, -3], 6), ([0, 3.3], 5), ([-10, 3.3], 5),
      ]
      for (position, index) in cases {
        let fighter = DuelFighter(position: position, yaw: -3 * .pi / 4, health: 100)
        stage.presentSpriteFixture(fighter, frame: frame)
        let points = pilot.visualPoints(relativeTo: stage.root)
        let wall = DungeonLayout.groundWalls[index]
        let low = SIMD3<Float>(wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y)
        let high = SIMD3<Float>(wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y)
        for aspect: Float in [1, 19.5 / 9] {
          let projection = CameraRig(
            offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: position,
            orthographicHeight: WorldCamera.orthographicHeight
          ).projection(aspect: aspect)
          #expect(
            !EnvironmentVisibility.obstructs(
              minimum: low, maximum: high, points: points, projection: projection))
          #expect(
            !EnvironmentPresentation.visualBoundsObstructed(
              minimum: low, maximum: high, points: points, projection: projection),
            "Wall \(index) is clear of the outside hero at \(position)")
          stage.presentSpriteFixtureContext(fighter, projection: projection)
          let entity = try #require(
            stage.root.findEntity(named: "environment.wall-top.ground.\(index)"))
          #expect(entity.isEnabledInHierarchy)
        }
      }
    }

    @Test func outdoorTraversalRestoresWallsAfterRealCutaways() async throws {
      let stage = DuelStage()
      try await stage.enableSpritePilot()
      var run = DungeonRun()
      func settle() {
        run.step(.init(), deltaTime: 1 / 60)
        for _ in 0..<30 { stage.present(run, deltaTime: 1 / 60) }
      }
      func wall(_ index: Int, visible: Bool) throws {
        let top = try #require(
          stage.root.findEntity(named: "environment.wall-top.ground.\(index)"))
        let base = try #require(
          stage.root.findEntity(named: "environment.wall-base.ground.\(index)"))
        #expect(top.isEnabledInHierarchy == visible)
        #expect(base.isEnabledInHierarchy)
        #expect(top.components[OpacityComponent.self] == nil, "settled tops are opaque or disabled")
      }
      settle()
      try wall(1, visible: true)
      try wall(3, visible: true)
      for position: SIMD2<Float> in [
        [3.2, 5.25], [3.2, -3], [3.2, -8.2], [-8, -8.2],
        [-19.2, -8.2], [-19.2, -5.5], [-19.2, 3.3], [-8, 3.3],
      ] {
        for _ in 0..<1800 {
          let remaining = position - run.hero.position
          if simd_length(remaining) < 0.055 { break }
          run.step(
            .init(movement: remaining / max(simd_length(remaining), 1)), deltaTime: 1 / 60)
          stage.present(run, deltaTime: 1 / 60)
        }
        #expect(simd_distance(run.hero.position, position) < 0.055)
        #expect(run.activeEncounter == nil && run.outcome == .fighting)
        settle()
        if position == [3.2, -3] { try wall(6, visible: true) }
        if position == [-8, -8.2] { try wall(4, visible: false) }
        if position == [-19.2, -5.5] { try wall(0, visible: true) }
        if position == [-8, 3.3] {
          try wall(3, visible: true)
          try wall(4, visible: true)
          try wall(5, visible: true)
        }
      }
    }

    @Test func aWallBetweenTheOldCornerRaysCannotCoverTheSpriteInterior() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frame(clip: "slash", direction: 0, sample: 2)
      let fighter = DuelFighter(position: [-13.7, -3], yaw: -3 * .pi / 4, health: 100)
      stage.presentSpriteFixture(fighter, frame: frame)
      let points = pilot.visualPoints(relativeTo: stage.root)
      let projection = CameraRig(
        offset: WorldCamera.offset,
        fieldOfView: WorldCamera.fieldOfView, over: fighter.position,
        orthographicHeight: WorldCamera.orthographicHeight
      ).projection(aspect: 1)
      let low = SIMD3<Float>(-11, 0.28, -0.5)
      let high = SIMD3<Float>(-10.7, 2.8, 2)
      // Capture-matched corners retain real depth; cutaway protection still covers the
      // entire projected silhouette rather than restoring the former five sparse rays.
      let report = pilot.meshReport(relativeTo: stage.root)
      #expect(points.count == 504 && report.worldPositions.count == points.count)
      #expect(points.map(\.y).max()! - points.map(\.y).min()! > 1)
      #expect(
        EnvironmentPresentation.visualBoundsObstructed(
          minimum: low, maximum: high,
          points: points, projection: projection))
      stage.presentSpriteFixtureContext(fighter, projection: projection)
      let wall = try #require(stage.root.findEntity(named: "environment.wall-top.ground.12"))
      #expect(!wall.isEnabledInHierarchy)
      // The white 3D control hides the sprite. Its cutaway inputs must remain identical.
      pilot.root.isEnabled = false
      #expect(pilot.visualPoints(relativeTo: stage.root).isEmpty)
      #expect(pilot.visualPoints(relativeTo: stage.root, includingHidden: true) == points)
      stage.presentSpriteFixtureContext(fighter, projection: projection)
      #expect(!wall.isEnabledInHierarchy)
    }
  }
#endif
