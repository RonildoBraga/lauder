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
