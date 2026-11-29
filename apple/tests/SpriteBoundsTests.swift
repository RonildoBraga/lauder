#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct SpriteBoundsTests {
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
      #expect(
        !EnvironmentVisibility.obstructs(
          minimum: low, maximum: high,
          points: points, projection: projection))
      // Canonical frame pixel(148,110) is opaque; its centre lies between the old five rays.
      let opaque = pilot.pixelWorld([148.5, 110.5], frame: frame, relativeTo: stage.root)
      #expect(
        EnvironmentVisibility.obstructs(
          minimum: low, maximum: high,
          points: [opaque], projection: projection))
      #expect(
        EnvironmentPresentation.visualBoundsObstructed(
          minimum: low, maximum: high,
          points: points, projection: projection))
      stage.presentSpriteFixtureContext(fighter, projection: projection)
      let wall = try #require(stage.root.findEntity(named: "environment.wall-top.ground.12"))
      #expect(!wall.isEnabledInHierarchy)
    }
  }
#endif
