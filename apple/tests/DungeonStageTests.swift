import RealityKit
import Testing
import simd

@testable import Lauder

@MainActor
struct DungeonStageTests {
  @Test(arguments: [MannequinStyle.continuous, .held], [Float(0), 0.37, 1.8])
  func guardedShieldKeepsItsActualBackGripReachableDuringTravel(
    style: MannequinStyle, yaw: Float
  ) throws {
    var duel = DuelSimulation(heroPosition: .zero, heroYaw: yaw, obstacles: [], enemyEnabled: false)
    let stage = DuelStage(style: style)
    let body = try #require(stage.root.findEntity(named: "duel.hero"))
    let shield = try #require(body.findEntity(named: "hero.shield"))
    let hand = try #require(body.findEntity(named: "hero.socket.hand.L"))
    let directions: [SIMD2<Float>] = [[0, -1], [1, 0], [0, 1], [-1, 0]]
    let intendedGrip = SIMD3<Float>(-0.18, 1.05, -0.44)
    for frame in 0..<180 {
      duel.step(.init(movement: directions[frame / 45], guardHeld: true), deltaTime: 1 / 120)
      stage.present(duel, deltaTime: 1 / 120)
      #expect(duel.hero.guarding && shield.isEnabledInHierarchy)
      #expect(shield.orientation.vector == SIMD4<Float>(0, 0, 0, 1))
      #expect(shield.orientation.act([0, 0, 0.08]) == SIMD3<Float>(0, 0, 0.08))
      let actualGrip = shield.convert(position: [0, 0, 0.08], to: body)
      #expect(simd_distance(actualGrip, intendedGrip) < 0.00001)
      #expect(simd_distance(hand.position(relativeTo: body), actualGrip) < 0.001)
      #if DEBUG
        #expect(stage.heroPresentation.leftGripGap < 0.001)
      #endif
    }
  }

  @Test func missionMarkersKeepPackageMedicineAndShortcutStateIndependent() throws {
    var run = try MissionTestRoute.unlockedRun()
    let stage = DuelStage()
    let supplies = try #require(stage.root.findEntity(named: "dungeon.supplies.available"))
    let recovered = try #require(stage.root.findEntity(named: "dungeon.supplies.recovered"))
    let medical = try #require(stage.root.findEntity(named: "dungeon.healing.available"))
    let spent = try #require(stage.root.findEntity(named: "dungeon.healing.spent"))
    let door = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
    let control = try #require(stage.root.findEntity(named: "environment.shortcut-control"))
    let lockedControl = try #require(
      control.findEntity(named: "environment.shortcut-control.locked"))
    let openControl = try #require(control.findEntity(named: "environment.shortcut-control.open"))
    let exit = try #require(stage.root.findEntity(named: "dungeon.exit"))
    let lockedExit = try #require(exit.findEntity(named: "dungeon.exit.locked"))
    let readyExit = try #require(exit.findEntity(named: "dungeon.exit.ready"))
    stage.present(run, deltaTime: 0)
    #expect(control.isEnabled && openControl.isEnabled && !lockedControl.isEnabled)
    #expect(!door.isEnabled && supplies.isEnabled && medical.isEnabled && !spent.isEnabled)
    #expect(exit.isEnabled && lockedExit.isEnabled && !readyExit.isEnabled)
    run.retry()
    stage.present(run, deltaTime: 0)
    #expect(!control.isEnabled && openControl.isEnabled && !door.isEnabled)
    #expect(!run.suppliesRecovered && !run.healingUsed)
    try MissionTestRoute.recoverSupplies(&run)
    try #require(run.suppliesRecovered && !run.healingUsed)
    let hero = run.hero
    let minimums = run.obstacles.map(\.minimum)
    let maximums = run.obstacles.map(\.maximum)
    for _ in 0..<3 { stage.present(run, deltaTime: DuelSimulation.fixedStep) }
    #expect(!supplies.isEnabled && recovered.isEnabled && medical.isEnabled && !spent.isEnabled)
    #expect(exit.isEnabled && readyExit.isEnabled && !lockedExit.isEnabled)
    #expect(run.hero == hero, "presentation cannot award healing or move the hero")
    #expect(run.obstacles.map(\.minimum) == minimums && run.obstacles.map(\.maximum) == maximums)
    try MissionTestRoute.returnOutside(&run)
    stage.present(run, deltaTime: 0)
    #expect(run.outcome == .won && readyExit.isEnabled)
    run.retry()
    stage.resetMotion()
    stage.present(run, deltaTime: 0)
    #expect(exit.isEnabled && lockedExit.isEnabled && !readyExit.isEnabled)
    #expect(!supplies.isEnabled && !recovered.isEnabled && !medical.isEnabled && !spent.isEnabled)
    #expect(!run.suppliesRecovered && !run.healingUsed)
    #expect(!door.isEnabled && openControl.isEnabled)
    run.restart()
    stage.resetMotion()
    stage.present(run, deltaTime: 0)
    #expect(door.isEnabled && lockedControl.isEnabled && !openControl.isEnabled)
  }

  #if DEBUG
    @Test func consumedInteriorPropsStayConcealedOutsideAndRestoreAfterRealReentry() throws {
      var run = DungeonRun()
      try MissionTestRoute.enterWorkshop(&run)
      for _ in 0..<1800 where run.simulation.hitsTaken == 0 {
        run.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      }
      try #require(run.hero.health == 60)
      try MissionTestRoute.defeatActiveEnemy(&run)
      for point: SIMD2<Float> in [
        [-4, -1.8], [-8, -1.8], DungeonLayout.healingPosition, DungeonLayout.shortcutControl,
      ] {
        try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
      }
      try MissionTestRoute.recoverSupplies(&run)
      try #require(run.suppliesRecovered && run.healingUsed && run.shortcutOpen)
      let stage = DuelStage()
      let names = [
        "dungeon.supplies.available", "dungeon.supplies.recovered", "dungeon.healing.available",
        "dungeon.healing.spent", "environment.shortcut-control",
      ]
      let props = try names.map { try #require(stage.root.findEntity(named: $0)) }
      stage.present(run, deltaTime: 0)
      #expect(
        stage.interiorVisible && props[1].isEnabledInHierarchy && props[3].isEnabledInHierarchy)
      #expect(!props[0].isEnabledInHierarchy && !props[2].isEnabledInHierarchy)
      for point: SIMD2<Float> in [
        [-17, -1.2], [-17, -3], [-20, -3], [-20, -8.2], [-15.25, -8.2],
      ] {
        try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
      }
      stage.present(run, deltaTime: 0)
      #expect(!stage.interiorVisible && stage.cutawayLevels["house"] == 0.28)
      #expect(props.allSatisfy { !$0.isEnabledInHierarchy })
      let exit = try #require(stage.root.findEntity(named: "dungeon.exit"))
      #expect(exit.isEnabledInHierarchy && run.suppliesRecovered && run.healingUsed)
      for point: SIMD2<Float> in [[-20, -8.2], [-20, -3], [-17, -3], [-15.5, -1.2]] {
        try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
      }
      stage.present(run, deltaTime: 0)
      #expect(
        stage.interiorVisible && props[1].isEnabledInHierarchy && props[3].isEnabledInHierarchy)
      #expect(!props[0].isEnabledInHierarchy && !props[2].isEnabledInHierarchy)
      #expect(props[4].isEnabledInHierarchy && run.suppliesRecovered && run.healingUsed)
    }
  #endif

  @Test
  func packageAndMedicalGeometryKeepSeparateSupportedTriggersAndAreNeverSolid() throws {
    let stage = DuelStage()
    let package = try #require(stage.root.findEntity(named: "dungeon.supplies.available"))
    let medical = try #require(stage.root.findEntity(named: "dungeon.healing.available"))
    let packageBounds = package.visualBounds(relativeTo: stage.root)
    let medicalBounds = medical.visualBounds(relativeTo: stage.root)
    for (bounds, area, level) in [
      (packageBounds, DungeonLayout.suppliesArea, DungeonLayout.suppliesLevel),
      (medicalBounds, DungeonLayout.healingArea, DungeonLayout.healingLevel),
    ] {
      #expect(area.contains([bounds.min.x, bounds.min.z]))
      #expect(area.contains([bounds.max.x, bounds.max.z]))
      #expect(abs(bounds.min.y - DungeonLayout.level(level).elevation) < 0.0001)
    }
    #expect(simd_distance(DungeonLayout.suppliesPosition, DungeonLayout.healingPosition) > 5)
    #expect(packageBounds.extents.y > medicalBounds.extents.y)
    for name in [
      "dungeon.supplies.available", "dungeon.supplies.recovered", "dungeon.healing.available",
      "dungeon.healing.spent", "environment.shortcut-control", "dungeon.exit",
    ] {
      let marker = try #require(stage.root.findEntity(named: name))
      for entity in descendants(of: marker) {
        #expect(entity.components[CollisionComponent.self] == nil)
        #expect(entity.components[InputTargetComponent.self] == nil)
      }
    }
  }

  @Test
  func buildingWallsRetainSharedFootprintsWhileOnlyTheirVisualTopsCutAway() throws {
    let stage = DuelStage()
    let data = WorldPresentationDefinition.shared.environment
    let models = try data.nodes.filter { $0.box != nil }.map { node in
      try #require(stage.root.findEntity(named: node.name))
    }
    for authored in data.wallTops {
      let top = try #require(stage.root.findEntity(named: authored.node))
      let t = top.visualBounds(relativeTo: stage.root)
      #expect(
        simd_distance(t.min, WorldPresentationDefinition.Bounds.vector(authored.minimum)) < 0.0001)
      #expect(
        simd_distance(t.max, WorldPresentationDefinition.Bounds.vector(authored.maximum)) < 0.0001)
      let bases = models.filter { model in
        let b = model.visualBounds(relativeTo: stage.root)
        return abs(b.max.y - t.min.y) < 0.0001 && b.min.y < b.max.y
          && simd_distance(SIMD2(b.min.x, b.min.z), SIMD2(t.min.x, t.min.z)) < 0.0001
          && simd_distance(SIMD2(b.max.x, b.max.z), SIMD2(t.max.x, t.max.z)) < 0.0001
      }
      let startsAtCut = authored.cut.levels.contains { abs($0 - t.min.y) < 0.0001 }
      #expect(
        bases.count == (startsAtCut ? 1 : 0), "Floating headers must keep their real apertures")
      if let base = bases.first {
        let b = base.visualBounds(relativeTo: stage.root)
        #expect(abs(b.min.y - authored.cut.minimum[1]) < 0.0001)
        #expect(abs(b.max.y - b.min.y - 0.28) < 0.0001)
        #expect(base.components[CollisionComponent.self] == nil)
      }
      #expect(top.components[CollisionComponent.self] == nil)
    }
    #expect(stage.root.findEntity(named: "environment.roof") != nil)
    #expect(stage.root.findEntity(named: "duel.blocker.0") == nil)
  }

  @Test
  func cameraCutawaysProtectActualHeroAndVisibleEnemyWithoutChangingTheirRules() throws {
    var run = DungeonRun()
    for waypoint: SIMD2<Float> in [[3.25, 5.25], [3.25, 0.75], [0, 1.2]] {
      #expect(walk(&run, to: waypoint))
    }
    let stage = DuelStage()
    let hero = run.hero
    let enemy = try #require(run.visibleEnemy)
    let rig = CameraRig(
      offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: run.hero.position,
      orthographicHeight: WorldCamera.orthographicHeight(forPitch: 35))
    let view = rig.projection(aspect: 19.5 / 9)
    stage.present(run, deltaTime: 0, projection: view)
    #expect(!stage.environmentRoofVisible)
    #expect(stage.environmentCutWallCount > 0)
    let environment = try #require(stage.root.findEntity(named: "environment"))
    for actor in [hero, enemy] {
      for height: Float in [0.15, 0.95, 1.7] {
        let point = SIMD3<Float>(actor.position.x, height, actor.position.y)
        for group in environment.children
        where group.name.hasPrefix("environment.walls.") && group.isEnabled {
          for top in group.children
          where top.name.hasPrefix("environment.wall-top.") && top.isEnabled {
            let bounds = top.visualBounds(relativeTo: environment)
            #expect(
              !SectionCutaway.obstructs(
                minimum: bounds.min, maximum: bounds.max,
                body: .init(minimum: point, maximum: point), projection: view),
              "\(top.name) must not hide the hero or visible nearby threat")
          }
        }
      }
    }
    #expect(run.hero == hero && run.visibleEnemy == enemy)
    #expect(DungeonLayout.obstacles(shortcutOpen: false).contains { $0.minimum.x == 2 })
  }

  @Test func anIndoorPursuerCannotOpenTheExteriorForAnOutsideHero() throws {
    var run = DungeonRun()
    for waypoint: SIMD2<Float> in [[3.25, 5.25], [3.25, 0.75], [0, 1.2], [3.2, 1.2]] {
      try #require(walk(&run, to: waypoint))
    }
    try #require(run.activeEncounter != nil)
    try #require(!DungeonLayout.buildingBounds.contains(run.hero.position))
    try #require(
      run.enemies.contains { DungeonLayout.buildingBounds.contains($0.fighter.position) })
    #expect(run.visibleEnemies.allSatisfy { run.simulation.canEngage($0.fighter) })
    let stage = DuelStage()
    stage.present(run, deltaTime: 0)
    #expect(stage.environmentRoofVisible)
    #expect(stage.root.findEntity(named: "environment.floor.upper") == nil)
    #expect(stage.root.findEntity(named: "environment.floor.cellar") == nil)
    let walls = try HousePresentationFixture.tops(for: 5, in: stage.root)
    #expect(
      walls.allSatisfy {
        $0.isEnabledInHierarchy && $0.components[OpacityComponent.self] == nil
      })
  }

  @Test
  func blockedDoorwayAngleDoesNotExposeAnOpponentBeforeActualEntry() throws {
    var run = DungeonRun()
    let stage = DuelStage()
    stage.present(run, deltaTime: 0)
    let enemy = try #require(stage.root.findEntity(named: "duel.enemy"))
    let focus = try #require(stage.root.findEntity(named: "duel.focus-ring"))
    let warning = try #require(stage.root.findEntity(named: "duel.attack-warning"))
    #expect(!enemy.isEnabled && !focus.isEnabled && !warning.isEnabled)
    // A solid facade cannot reveal a guard; actual room entry admits the encounter.
    for waypoint: SIMD2<Float> in [
      [0, 7], [0, 5.25], [3.25, 5.25], [3.25, -3],
    ] {
      #expect(walk(&run, to: waypoint))
    }
    #expect(
      run.activeEncounter == nil && run.visibleEnemy == nil,
      "the solid facade keeps the guard concealed")
    stage.present(run, deltaTime: 0)
    #expect(!enemy.isEnabled && !focus.isEnabled && !warning.isEnabled)
    #expect(walk(&run, to: [3.25, 0.75]))
    #expect(walk(&run, to: DungeonLayout.firstEntry))
    run.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    stage.present(run, deltaTime: 0)
    #expect(run.activeEncounter == 0 && run.isFocused)
    #expect(enemy.isEnabled && focus.isEnabled)
    run.restart()
    stage.resetMotion()
    stage.present(run, deltaTime: 0)
    #expect(!enemy.isEnabled && !focus.isEnabled && !warning.isEnabled)
  }

  @Test(arguments: [DuelAction.Kind.sweep, .thrust])
  func dungeonWindupCachesItsReachableCueWithoutChangingTheCommittedAttack(
    kind: DuelAction.Kind
  ) throws {
    var run = DungeonRun()
    let stage = DuelStage()
    for waypoint: SIMD2<Float> in [[0, 7], [0, 5.25], [3.25, 5.25], [3.25, 0.75], [0, 1.2]] {
      #expect(walk(&run, to: waypoint))
    }
    // Travel leaves the hero facing the last waypoint. Acquire the actual opponent so
    // held Guard faces its attacks while this presentation fixture waits through the sweep.
    run.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(run.isFocused)
    for _ in 0..<1800 {
      if run.enemy?.action?.phase == .windup && run.enemy?.action?.kind == kind { break }
      run.step(.init(guardHeld: true), deltaTime: DuelSimulation.fixedStep)
    }
    let enemy = try #require(run.enemy)
    let action = try #require(enemy.action)
    #expect(action.phase == .windup && action.kind == kind)
    stage.present(run, deltaTime: 0)
    let warning = try #require(stage.root.findEntity(named: "duel.attack-warning"))
    let clipped = try #require(warning.findEntity(named: "duel.attack-warning.reachable"))
    let fill = try #require(clipped.children.first as? ModelEntity)
    let mesh = try #require(fill.model?.mesh)
    let part = try #require(mesh.contents.models.first?.parts.first)
    #expect(warning.isEnabled && clipped.isEnabled)
    #expect(stage.visibleWarningKinds == [kind == .sweep ? "sweep" : "thrust"])
    #expect(stage.warningTriangleCount > 0)
    let indices = try #require(part.triangleIndices?.elements)
    let positions = part.positions.elements
    #expect(indices.count == stage.warningTriangleCount * 3, "RealityKit may deduplicate vertices")
    let surface = DuelSpace.house(shortcutOpen: run.shortcutOpen).warningSurface(at: enemy.location)
    for index in stride(from: 0, to: indices.count, by: 3) {
      let points = (index..<(index + 3)).map { positions[Int(indices[$0])] }
      let rendered = points.map { fill.convert(position: $0, to: stage.root) }
      for (point, actual) in zip(points, rendered) {
        #expect(simd_distance(actual, point + SIMD3(0, 0.004, 0)) < 0.00001)
      }
      let triangle = AttackWarningGeometry.Triangle(
        a: [rendered[0].x, rendered[0].z], b: [rendered[1].x, rendered[1].z],
        c: [rendered[2].x, rendered[2].z])
      #expect(
        surface.patches.contains { patch in
          rendered.allSatisfy { point in
            let ground = SIMD2<Float>(point.x, point.z)
            return patch.bounds.contains(ground)
              && abs(point.y - 0.004 - patch.elevation(at: ground)) < 0.00001
          }
            && AttackWarningGeometry.isReachable(
              triangle, from: enemy.position, floors: surface.floors, obstacles: patch.obstacles,
              radius: DuelArena.radius)
        },
        "the actual indexed geometry retains its physical surface height and interior certificate")
    }
    #expect(warning.position == [0, 0.004, 0])
    #expect(warning.orientation.vector == SIMD4<Float>(0, 0, 0, 1))
    #expect(warning.orientation.act([1, 0, 0]) == SIMD3<Float>(1, 0, 0))
    let generation = stage.warningGenerationCount
    let hero = run.hero
    for _ in 0..<30 { stage.present(run, deltaTime: 0) }
    #expect(stage.warningGenerationCount == generation)
    #expect(
      fill.model?.mesh === mesh, "a frozen accepted wind-up does not rebuild the mesh each frame")
    #expect(
      run.enemy?.action == action && run.hero == hero, "presentation never changes combat rules")
    stage.stopFeedback()
    #expect(
      !warning.isEnabled && stage.visibleWarningKinds.isEmpty && stage.warningTriangleCount == 0)
    stage.present(run, deltaTime: 0)
    #expect(warning.isEnabled && stage.warningGenerationCount == generation + 1)
    for _ in 0..<180 {
      if run.enemy?.action?.phase != .windup { break }
      run.step(.init(guardHeld: true), deltaTime: DuelSimulation.fixedStep)
    }
    stage.present(run, deltaTime: 0)
    #expect(run.enemy?.action?.phase == .active)
    #expect(run.hero.health == DuelSimulation.heroMaxHealth)
    #expect(
      !warning.isEnabled && stage.visibleWarningKinds.isEmpty && stage.warningTriangleCount == 0)
  }

  @Test
  func fixedEnemySwordTracksTheAuthoritativeTipAcrossBothAttackPhases() throws {
    var duel = DuelSimulation(
      heroPosition: [-2, 0.3], enemyPosition: [-2, -1.5],
      obstacles: DungeonLayout.obstacles(shortcutOpen: false), enemyHome: [-2, -1.5])
    let stage = DuelStage()
    let actor = try #require(stage.root.findEntity(named: "duel.enemy"))
    let weapon = try #require(actor.findEntity(named: "enemy.weapon"))
    let blade = try #require(actor.findEntity(named: "enemy.blade") as? ModelEntity)
    let mesh = try #require(blade.model?.mesh)
    var phases: Set<String> = []
    for _ in 0..<1800 {
      duel.step(.init(guardHeld: true), deltaTime: DuelSimulation.fixedStep)
      guard let action = duel.enemy.action else { continue }
      let key = "\(action.kind)-\(action.phase)"
      guard phases.insert(key).inserted else { continue }
      stage.present(duel, deltaTime: DuelSimulation.fixedStep)
      let tip = weapon.convert(position: [0, 0, -1.7], to: actor)
      let expected =
        SIMD3<Float>(0, 1.08, 0)
        + simd_quatf(angle: action.bladeAngle, axis: [0, 1, 0]).act([0, 0, -action.bladeReach])
      #expect(simd_distance(tip, expected) < 0.0001)
      #expect(blade.model?.mesh === mesh, "thrust moves a fixed sword instead of stretching it")
      if phases.count == 6 { break }
    }
    #expect(phases.count == 6, "both sweep and thrust were sampled in preparation/contact/recovery")
  }

  private func walk(_ run: inout DungeonRun, to destination: SIMD2<Float>) -> Bool {
    for _ in 0..<900 {
      let remaining = destination - run.hero.position
      if simd_length(remaining) < 0.055 { return true }
      let movement = remaining / max(simd_length(remaining), 1)
      run.step(.init(movement: movement), deltaTime: 1 / 60)
      if run.outcome != .fighting { return false }
    }
    return false
  }

  private func descendants(of root: Entity) -> [Entity] {
    [root] + root.children.flatMap { descendants(of: $0) }
  }
}
