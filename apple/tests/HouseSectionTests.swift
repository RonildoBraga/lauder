#if DEBUG
  import RealityKit
  import Testing

  @testable import Lauder

  @MainActor
  struct HouseSectionTests {
    @Test func authoredGeometryAndBakedChildrenRetainExactlyOneSectionOwner() async throws {
      let stage = DuelStage()
      #expect(stage.sectionValidationErrors.isEmpty)
      try await stage.enableHouseTextures()
      #expect(stage.sectionValidationErrors.isEmpty)
      #expect(stage.root.findEntity(named: "environment.section.house.cap") != nil)
    }

    @Test func cellarComparisonHidesGroundGateAndRestoresItOnReturn() throws {
      let stage = DuelStage()
      let gate = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
      for level: DungeonLayout.Level in [.cellar, .ground] {
        let fighter = DuelFighter(
          position: DungeonLayout.healingPosition, location: .init(level: level), yaw: 0,
          health: 100)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView,
          over: fighter.position, orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        stage.presentSpriteFixtureContext(fighter, projection: projection)
        #expect(gate.isEnabledInHierarchy == (level != .cellar))
      }
    }

    @Test func aPermittedDoorwayGuardIsVisibleBeforeItsFirstAttack() throws {
      for (hero, guardPosition, opening): (SIMD2<Float>, SIMD2<Float>, String) in [
        ([2.5, 0.75], [1.65, 0.75], "house-entrance"),
        ([-18.8, -3], [-17.8, -3], "service-shortcut"),
      ] {
        var duel = DuelSimulation(heroPosition: hero, enemyEnabled: false, endsOnEnemyDefeat: false)
        duel.useHouse(shortcutOpen: true)
        duel.beginEncounter(at: guardPosition, leash: 5.5, firstAttack: .sweep, id: 8)
        let enemy = try #require(duel.opponents.first?.fighter)
        try #require(duel.canEngage(enemy))
        let environment = EnvironmentPresentation()
        let view = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView,
          over: hero, orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        environment.presentCalibration(
          fighter: duel.hero, projection: view,
          threats: [.init(at: [enemy.position.x, 0, enemy.position.y])])
        let shroud = try #require(
          environment.root.findEntity(named: "environment.section.house.opening.\(opening).parent"))
        #expect(!shroud.isEnabledInHierarchy)
        #expect(!environment.interiorVisible)
        let floor = try #require(
          environment.root.findEntity(named: "environment.doorstep.\(opening)"))
        #expect(floor.isEnabledInHierarchy)
        #expect(floor.components[CollisionComponent.self] == nil)
        let bounds = floor.visualBounds(relativeTo: environment.root)
        #expect(bounds.min.x <= enemy.position.x && bounds.max.x >= enemy.position.x)
        #expect(bounds.min.z <= enemy.position.y && bounds.max.z >= enemy.position.y)
        #expect(bounds.min.y >= 0 && bounds.max.y < 0.01)
        #expect(
          environment.root.findEntity(named: "environment.workshop-mark")?.isEnabledInHierarchy
            == false)
        environment.presentCalibration(fighter: duel.hero, projection: view)
        #expect(!floor.isEnabledInHierarchy, "A sealed doorway must not leave a floor visible")
      }
    }
  }
#endif
