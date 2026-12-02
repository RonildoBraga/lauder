#if DEBUG
  import RealityKit
  import Testing

  @testable import Lauder

  @MainActor
  struct HouseSectionTests {
    @Test func staticStairViewUsesALegalLitGroundLanding() async throws {
      let stage = DuelStage()
      try await stage.enableSceneSprites()
      _ = try HouseTextureComparison(
        view: "stairs", stage: stage, camera: WorldCamera(), ruleClock: 0)
      let body = try #require(stage.root.findEntity(named: "duel.hero"))
      let position = body.position(relativeTo: stage.root)
      let point = SIMD2(position.x, position.z)
      #expect(
        DuelSpace.house(shortcutOpen: false).collision(at: .init()).canTraverse(
          from: point, to: point))
      #expect(point != DungeonLayout.stairs[0].start)
      let lighting = try SpriteLighting.load()
      let tint = lighting.sample(at: point, level: .ground, shortcutOpen: false)
      #expect(max(tint.x, max(tint.y, tint.z)) > lighting.minimum)
    }

    @Test func retainedDoorwayExposureKeepsTheShroudAndFootingInSync() throws {
      for (hero, guardPosition, opening): (SIMD2<Float>, SIMD2<Float>, String) in [
        ([2.42, 0.15], [1.35, 0.15], "house-entrance"),
        ([-18.57, -3], [-17.5, -3], "service-shortcut"),
      ] {
        let fighter = DuelFighter(position: hero, yaw: 0, health: 100)
        var guardFighter = DuelFighter(position: guardPosition, yaw: 0, health: 100)
        guardFighter.doorwayExposed = true
        #expect(!DungeonLayout.isExposedAtExteriorDoor(guardPosition, level: .ground))
        let stage = DuelStage()
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: hero,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        stage.presentSpriteFixtureContext(
          fighter, projection: projection, opponents: [.init(id: 0, fighter: guardFighter)],
          shortcutOpen: opening == "service-shortcut")
        let shroud = try #require(
          stage.root.findEntity(named: "environment.section.house.opening.\(opening).parent"))
        let floor = try #require(stage.root.findEntity(named: "environment.doorstep.\(opening)"))
        let body = try #require(stage.root.findEntity(named: "duel.enemy"))
        #expect(!shroud.isEnabledInHierarchy && body.isEnabledInHierarchy)
        #expect(floor.isEnabledInHierarchy && !stage.interiorVisible)
        let bounds = floor.visualBounds(relativeTo: stage.root)
        #expect(bounds.min.x <= guardPosition.x && bounds.max.x >= guardPosition.x)
        stage.presentSpriteFixtureContext(fighter, projection: projection)
        #expect(shroud.isEnabledInHierarchy && !floor.isEnabledInHierarchy)
        #expect(!body.isEnabledInHierarchy && !stage.interiorVisible)
      }
    }

    @Test func authoredGeometryAndBakedChildrenRetainExactlyOneSectionOwner() async throws {
      let stage = DuelStage()
      #expect(stage.sectionValidationErrors.isEmpty)
      try await stage.enableHouseSprites()
      #expect(stage.sectionValidationErrors.isEmpty)
      #expect(stage.root.findEntity(named: "environment.section.house.cap") != nil)
    }

    @Test func cellarComparisonHidesGroundGateAndRestoresItOnReturn() throws {
      let stage = DuelStage()
      let gate = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
      for level: DungeonLayout.Level in [.cellar, .ground] {
        let fighter = DuelFighter(
          position: DungeonLayout.suppliesPosition, location: .init(level: level), yaw: 0,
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

    @Test func staticDoorContactsShowTheActualGuardWithoutRevealingTheRoom() throws {
      for (hero, guardPosition, opening, shortcutOpen):
        (
          SIMD2<Float>, SIMD2<Float>, String, Bool
        ) in [
          ([2.65, -0.25], [1.93, -0.01], "house-entrance", false),
          ([-18.6, -4], [-17.85, -4.13], "service-shortcut", true),
        ]
      {
        let fighter = DuelFighter(position: hero, yaw: .pi / 4, health: 100)
        let guardFighter = DuelFighter(
          position: guardPosition, yaw: Movement.yaw(towards: hero - guardPosition), health: 100)
        let motion = DuelSpace.house(shortcutOpen: shortcutOpen).collision(at: fighter.location)
        for point in [hero, guardPosition] {
          #expect(motion.canTraverse(from: point, to: point))
        }
        #expect(!InteriorMembership(position: hero, level: .ground).inside)
        let stage = DuelStage()
        stage.presentHeroSnapshot(fighter, deltaTime: 0)
        let projection = CameraRig(
          offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: hero,
          orthographicHeight: WorldCamera.orthographicHeight
        ).projection(aspect: 2)
        let opponent = DuelOpponent(id: 0, fighter: guardFighter)
        stage.presentSpriteFixtureContext(
          fighter, projection: projection, opponents: [opponent], shortcutOpen: shortcutOpen)
        let body = try #require(stage.root.findEntity(named: "duel.enemy"))
        let weapon = try #require(stage.root.findEntity(named: "enemy.weapon"))
        #expect(body.isEnabledInHierarchy && weapon.isEnabledInHierarchy)
        #expect(body.position(relativeTo: stage.root) == [guardPosition.x, 0, guardPosition.y])
        #expect(stage.enemyPresentation.selectedClip == "idle")
        #expect(stage.warningIDs.isEmpty)
        #expect(!stage.interiorVisible && stage.sectionValidationErrors.isEmpty)
        let shroud = try #require(
          stage.root.findEntity(named: "environment.section.house.opening.\(opening).parent"))
        #expect(!shroud.isEnabledInHierarchy)
        let floor = try #require(stage.root.findEntity(named: "environment.doorstep.\(opening)"))
        #expect(floor.isEnabledInHierarchy && floor.components[CollisionComponent.self] == nil)
        let bounds = floor.visualBounds(relativeTo: stage.root)
        #expect(bounds.min.x <= guardPosition.x && bounds.max.x >= guardPosition.x)
        #expect(bounds.min.z <= guardPosition.y && bounds.max.z >= guardPosition.y)
        #expect(bounds.min.y >= 0 && bounds.max.y < 0.01)
        for name in ["environment.workshop-mark", "environment.service-mark"] {
          #expect(stage.root.findEntity(named: name)?.isEnabledInHierarchy == false)
        }
        let gate = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
        #expect(gate.isEnabledInHierarchy == !shortcutOpen)
        stage.presentSpriteFixtureContext(
          fighter, projection: projection, shortcutOpen: shortcutOpen)
        #expect(!body.isEnabledInHierarchy && !floor.isEnabledInHierarchy)
        #expect(shroud.isEnabledInHierarchy)
      }
    }
  }
#endif
