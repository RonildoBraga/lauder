#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct SpriteBoundsTests {
    @Test func contactCutawaysAreStableAcrossEveryIdleWalkAndRunPose() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = stage.spritePilot!
      let clearance = DuelArena.radius + PartyMotion.skin
      let cases: [(SIMD2<Float>, Int, Int, Bool)] = [
        ([2.3 + clearance, -3], 6, 1, false),
        ([-8, 2.3 + clearance], 5, 3, false),
        ([-8, -7.3 - clearance], 4, 2, true),
        ([-18.3 - clearance, 0], 8, 0, true),
      ]
      let frames = pilot.resources.atlas.frames.filter {
        ["idle", "walk", "run"].contains($0.clip)
      }
      for (position, index, perimeter, cutaway) in cases {
        var wrong: [String] = []
        for frame in frames {
          let fighter = DuelFighter(
            position: position, yaw: frame.yawDegrees * .pi / 180, health: 100)
          stage.presentSpriteFixture(fighter, frame: frame)
          let projection = CameraRig(
            offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: position,
            orthographicHeight: WorldCamera.orthographicHeight
          ).projection(aspect: 19.5 / 9)
          stage.presentSpriteFixtureContext(fighter, projection: projection)
          let walls = try HousePresentationFixture.tops(for: index, in: stage.root)
          let boundary = try HousePresentationFixture.tops(for: perimeter, in: stage.root)
          let cap = try #require(stage.root.findEntity(named: "environment.section.house.cap"))
          if walls.contains(where: { $0.isEnabledInHierarchy == cutaway })
            || boundary.contains(where: { !$0.isEnabledInHierarchy })
            || walls.contains(where: { $0.components[OpacityComponent.self] != nil })
            || stage.interiorVisible || cap.isEnabledInHierarchy != cutaway
            || (stage.cutawayLevels["house"] != nil) != cutaway
          {
            wrong.append(frame.id)
          }
        }
        #expect(wrong.isEmpty, "Wall \(index): unstable cutaways in \(wrong.prefix(8))")
      }
    }

    @Test func indoorContactNeverCutsTheWallBehindTheHeroAcrossAll416Poses() async throws {
      let stage = DuelStage(style: .continuous)
      try await stage.enableSpritePilot()
      let pilot = try #require(stage.spritePilot)
      let clearance = DuelArena.radius + PartyMotion.skin
      let cases: [(SIMD2<Float>, Int)] = [
        ([-14, -7 + clearance], 4), ([-8, -7 + clearance], 4),
        ([-2, -7 + clearance], 4), ([-18 + clearance, -5.5], 7),
        ([-18 + clearance, 0.5], 8), ([-6 + clearance, -5.5], 9),
        ([-6 + clearance, 0.5], 10), ([-10.7 + clearance, -5.5], 11),
        ([-10.7 + clearance, 0.5], 12),
      ]
      try #require(pilot.resources.atlas.frames.count == 416)
      for (position, index) in cases {
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: position,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 19.5 / 9)
        let walls = try HousePresentationFixture.tops(for: index, in: stage.root)
        var failed: [String] = []
        for frame in pilot.resources.atlas.frames {
          let fighter = DuelFighter(
            position: position, yaw: frame.yawDegrees * .pi / 180, health: 100)
          stage.presentSpriteFixture(fighter, frame: frame)
          stage.presentSpriteFixtureContext(fighter, projection: projection)
          if !stage.interiorVisible || !stage.cutawayLevels.isEmpty
            || walls.contains(where: { !$0.isEnabledInHierarchy })
            || walls.contains(where: { $0.components[OpacityComponent.self] != nil })
          {
            failed.append(frame.id)
          }
        }
        #expect(
          failed.isEmpty,
          "Indoor wall \(index) at \(position) changed for \(failed.count) poses: \(failed.prefix(8))"
        )
      }
    }

    @Test func pushingAndReleasingAgainstAnExteriorKeepsEveryFrameOpaque() async throws {
      let stage = DuelStage()
      try await stage.enableSpritePilot()
      var run = DungeonRun()
      for target: SIMD2<Float> in [[3.3, 5.25], [3.3, -3]] {
        for _ in 0..<1200 {
          let delta = target - run.hero.position
          if simd_length(delta) < 0.055 { break }
          run.step(.init(movement: delta / max(1, simd_length(delta))), deltaTime: 1 / 60)
        }
        try #require(simd_distance(run.hero.position, target) < 0.055)
      }
      let wallIndex = try #require(
        DungeonLayout.groundWalls.firstIndex {
          $0.role == .shell && $0.bounds.minimum.x >= DungeonLayout.buildingBounds.maximum.x - 0.001
            && $0.bounds.minimum.y < -2 && $0.bounds.maximum.y > -2
        })
      let walls = try HousePresentationFixture.tops(for: wallIndex, in: stage.root)
      let contact =
        DungeonLayout.groundWalls[wallIndex].bounds.maximum.x + DuelArena.radius + PartyMotion.skin
      var contactFrames = 0
      var unstableFrames = 0
      var changes = 0
      var previous: Bool?
      // Hold directly into the wall, release, then repeat with light/full stick and sliding.
      let segments: [(SIMD2<Float>, Int)] = [
        ([-1, 0], 120), (.zero, 30), ([-0.4, 0], 90), (.zero, 30),
        (simd_normalize([-1, -1]), 60), (simd_normalize([-1, 1]), 60),
        (.zero, 30), ([-1, 0], 90), (.zero, 30),
      ]
      for (movement, frames) in segments {
        for _ in 0..<frames {
          run.step(.init(movement: movement), deltaTime: 1 / 60)
          stage.present(run, deltaTime: 1 / 60)
          try #require(run.activeEncounter == nil && run.hero.position.x > 2.3)
          if abs(run.hero.position.x - contact) < 0.005 { contactFrames += 1 }
          let opaque =
            walls.allSatisfy {
              $0.isEnabledInHierarchy && ($0.components[OpacityComponent.self]?.opacity ?? 1) == 1
            }
            && stage.environmentRoofVisible
          if !opaque { unstableFrames += 1 }
          if let previous, previous != opaque { changes += 1 }
          previous = opaque
        }
      }
      #expect(contactFrames > 300, "the regression must hold real swept collision contact")
      #expect(
        unstableFrames == 0, "\(unstableFrames) outside frames faded; \(changes) visibility toggles"
      )
    }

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
          raysObstruct(
            minimum: [wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y],
            maximum: [wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y],
            points: points, projection: projection))
        stage.presentSpriteFixtureContext(fighter, projection: projection)
        let tops = try HousePresentationFixture.tops(for: index, in: stage.root)
        #expect(tops.allSatisfy { $0.isEnabledInHierarchy })
      }
    }

    @Test func clearExteriorAndPerimeterWallsRetainTheirOpaqueDepth() async throws {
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
            !raysObstruct(
              minimum: low, maximum: high, points: points, projection: projection))
          #expect(
            !SectionCutaway.obstructs(
              minimum: low, maximum: high,
              body: .init(at: [position.x, 0, position.y]), projection: projection),
            "Wall \(index) is clear of the outside body at \(position)")
          stage.presentSpriteFixtureContext(fighter, projection: projection)
          let entities = try HousePresentationFixture.tops(for: index, in: stage.root)
          #expect(entities.allSatisfy { $0.isEnabledInHierarchy })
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
        let tops = try HousePresentationFixture.tops(for: index, in: stage.root)
        #expect(tops.allSatisfy { $0.isEnabledInHierarchy == visible })
        if DungeonLayout.groundWalls[index].role == .shell {
          let bases = try HousePresentationFixture.bases(for: index, in: stage.root)
          #expect(bases.allSatisfy { $0.isEnabledInHierarchy })
        }
        #expect(
          tops.allSatisfy { $0.components[OpacityComponent.self] == nil },
          "settled tops are opaque or disabled")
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
        if position == [-19.2, -5.5] {
          try wall(0, visible: true)
          try wall(7, visible: false)
        }
        if position == [-8, 3.3] {
          try wall(3, visible: true)
          try wall(4, visible: true)
          try wall(5, visible: true)
        }
      }
    }

    @Test func stableBodyProtectionKeepsTheIndoorForegroundWallCutAcrossRenderArms() async throws {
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
      // Sprite depth remains capture-matched, but poses no longer choose cutaway geometry.
      let report = pilot.meshReport(relativeTo: stage.root)
      #expect(points.count == 504 && report.worldPositions.count == points.count)
      #expect(points.map(\.y).max()! - points.map(\.y).min()! > 1)
      #expect(
        SectionCutaway.obstructs(
          minimum: low, maximum: high,
          body: .init(at: [fighter.position.x, 0, fighter.position.y]), projection: projection))
      stage.presentSpriteFixtureContext(fighter, projection: projection)
      let walls = try HousePresentationFixture.tops(for: 12, in: stage.root)
      #expect(walls.allSatisfy { !$0.isEnabledInHierarchy })
      // The white 3D control hides the sprite. Its cutaway inputs must remain identical.
      pilot.root.isEnabled = false
      #expect(pilot.visualPoints(relativeTo: stage.root).isEmpty)
      #expect(pilot.visualPoints(relativeTo: stage.root, includingHidden: true) == points)
      stage.presentSpriteFixtureContext(fighter, projection: projection)
      #expect(walls.allSatisfy { !$0.isEnabledInHierarchy })
    }

    private func raysObstruct(
      minimum: SIMD3<Float>, maximum: SIMD3<Float>, points: [SIMD3<Float>],
      projection: CameraProjection
    ) -> Bool {
      points.contains { point in
        guard let screen = projection.screen(ofWorld: point),
          let ray = projection.ray(atScreen: screen),
          let entry = projection.entry(along: ray, minimum: minimum, maximum: maximum)
        else { return false }
        let end = simd_dot(point - ray.origin, ray.direction) / simd_length_squared(ray.direction)
        return entry < end - 0.05
      }
    }
  }
#endif
