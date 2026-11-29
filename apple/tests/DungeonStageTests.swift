import RealityKit
import Testing
import simd

@testable import Lauder

@MainActor
struct DungeonStageTests {
  @Test
  func missionMarkersKeepFullHealthSuppliesSeparateFromMedicalAndRestoreOnRetry() throws {
    var run = try MissionTestRoute.unlockedRun()
    let stage = DuelStage()
    let supplies = try #require(stage.root.findEntity(named: "dungeon.supplies.available"))
    let recovered = try #require(stage.root.findEntity(named: "dungeon.supplies.recovered"))
    let medical = try #require(stage.root.findEntity(named: "dungeon.healing.available"))
    let spent = try #require(stage.root.findEntity(named: "dungeon.healing.spent"))
    let door = try #require(stage.root.findEntity(named: "dungeon.shortcut.closed"))
    let control = try #require(stage.root.findEntity(named: "environment.upper-door-control"))
    let lockedControl = try #require(
      control.findEntity(named: "environment.upper-door-control.locked"))
    let openControl = try #require(control.findEntity(named: "environment.upper-door-control.open"))
    let exit = try #require(stage.root.findEntity(named: "dungeon.exit"))
    let lockedExit = try #require(exit.findEntity(named: "dungeon.exit.locked"))
    let readyExit = try #require(exit.findEntity(named: "dungeon.exit.ready"))

    stage.present(run, deltaTime: 0)
    #expect(control.isEnabled && openControl.isEnabled && !lockedControl.isEnabled)
    #expect(!door.isEnabled && !supplies.isEnabled && !medical.isEnabled && !exit.isEnabled)
    run.retry()
    stage.present(run, deltaTime: 0)
    #expect(!control.isEnabled && openControl.isEnabled && !door.isEnabled)
    #expect(exit.isEnabled && lockedExit.isEnabled && !readyExit.isEnabled)

    try MissionTestRoute.enterCellar(&run)
    try #require(run.hero.health == DuelSimulation.heroMaxHealth && !run.suppliesRecovered)
    stage.present(run, deltaTime: 0)
    #expect(supplies.isEnabled && !recovered.isEnabled)
    #expect(medical.isEnabled && !spent.isEnabled && !exit.isEnabled)
    try #require(walk(&run, to: DungeonLayout.healingPosition))
    try #require(run.suppliesRecovered && !run.healingUsed)
    let hero = run.hero
    let minimums = run.obstacles.map(\.minimum)
    let maximums = run.obstacles.map(\.maximum)
    for _ in 0..<3 { stage.present(run, deltaTime: DuelSimulation.fixedStep) }
    #expect(!supplies.isEnabled && recovered.isEnabled)
    #expect(medical.isEnabled && !spent.isEnabled, "full-health mission pickup preserves medicine")
    #expect(run.hero == hero, "markers do not award healing or move the hero")
    #expect(run.obstacles.map(\.minimum) == minimums && run.obstacles.map(\.maximum) == maximums)

    try MissionTestRoute.returnOutside(&run)
    stage.present(run, deltaTime: 0)
    #expect(run.outcome == .won && exit.isEnabled && readyExit.isEnabled && !lockedExit.isEnabled)
    #expect(!supplies.isEnabled && !recovered.isEnabled && !medical.isEnabled && !spent.isEnabled)
    run.retry()
    stage.resetMotion()
    stage.present(run, deltaTime: 0)
    #expect(exit.isEnabled && lockedExit.isEnabled && !readyExit.isEnabled)
    #expect(!door.isEnabled && openControl.isEnabled)
    try MissionTestRoute.enterCellar(&run)
    stage.present(run, deltaTime: 0)
    #expect(supplies.isEnabled && !recovered.isEnabled && medical.isEnabled && !spent.isEnabled)
    run.restart()
    stage.resetMotion()
    stage.present(run, deltaTime: 0)
    #expect(door.isEnabled && lockedControl.isEnabled && !openControl.isEnabled)
    #expect(exit.isEnabled && lockedExit.isEnabled && !readyExit.isEnabled)
  }

  @Test
  func packageAndMedicalGeometryAreDistinctInsideTheSharedTriggerAndNeverSolid() throws {
    let stage = DuelStage()
    let package = try #require(stage.root.findEntity(named: "dungeon.supplies.available"))
    let medical = try #require(stage.root.findEntity(named: "dungeon.healing.available"))
    let packageBounds = package.visualBounds(relativeTo: stage.root)
    let medicalBounds = medical.visualBounds(relativeTo: stage.root)
    for bounds in [packageBounds, medicalBounds] {
      #expect(DungeonLayout.healingArea.contains([bounds.min.x, bounds.min.z]))
      #expect(DungeonLayout.healingArea.contains([bounds.max.x, bounds.max.z]))
      #expect(abs(bounds.min.y - DungeonLayout.level(.cellar).elevation) < 0.0001)
    }
    #expect(packageBounds.max.x + 0.1 < medicalBounds.min.x)
    #expect(packageBounds.extents.y > medicalBounds.extents.y)
    for name in [
      "dungeon.supplies.available", "dungeon.supplies.recovered", "dungeon.healing.available",
      "dungeon.healing.spent", "environment.upper-door-control", "dungeon.exit",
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
    for storey in DungeonLayout.levels {
      for (index, wall) in storey.walls.enumerated() {
        let base = try #require(
          stage.root.findEntity(named: "environment.wall-base.\(storey.id).\(index)"))
        let top = try #require(
          stage.root.findEntity(named: "environment.wall-top.\(storey.id).\(index)"))
        let b = base.visualBounds(relativeTo: stage.root)
        let t = top.visualBounds(relativeTo: stage.root)
        for bounds in [b, t] {
          #expect(simd_distance(SIMD2(bounds.min.x, bounds.min.z), wall.bounds.minimum) < 0.0001)
          #expect(simd_distance(SIMD2(bounds.max.x, bounds.max.z), wall.bounds.maximum) < 0.0001)
        }
        #expect(abs(b.min.y - storey.elevation) < 0.0001)
        #expect(abs(b.max.y - storey.elevation - 0.28) < 0.0001)
        #expect(abs(t.min.y - b.max.y) < 0.0001)
        #expect(abs(t.max.y - storey.elevation - wall.height) < 0.0001)
        #expect(base.components[CollisionComponent.self] == nil)
        #expect(top.components[CollisionComponent.self] == nil)
      }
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
              !EnvironmentVisibility.obstructs(
                minimum: bounds.min, maximum: bounds.max, points: [point], projection: view),
              "\(top.name) must not hide the hero or visible nearby threat")
          }
        }
      }
    }
    #expect(run.hero == hero && run.visibleEnemy == enemy)
    #expect(DungeonLayout.obstacles(shortcutOpen: false).contains { $0.minimum.x == 2 })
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
    // This doorway angle remains blocked by the conservative staircase footprint.
    // Actual room entry must precede the visible and focusable encounter.
    for waypoint: SIMD2<Float> in [
      [0, 7], [0, 5.25], [3.25, 5.25], [3.25, 0.75], [1.9, 1.2],
    ] {
      #expect(walk(&run, to: waypoint))
    }
    #expect(
      run.activeEncounter == nil && run.visibleEnemy == nil,
      "the stair footprint blocks this conservative sightline")
    stage.present(run, deltaTime: 0)
    #expect(!enemy.isEnabled && !focus.isEnabled && !warning.isEnabled)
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
    let obstacles = DungeonLayout.obstacles(shortcutOpen: run.shortcutOpen)
    for index in stride(from: 0, to: indices.count, by: 3) {
      let points = (index..<(index + 3)).map { positions[Int(indices[$0])] }
      let triangle = AttackWarningGeometry.Triangle(
        a: [points[0].x, points[0].z], b: [points[1].x, points[1].z],
        c: [points[2].x, points[2].z])
      #expect(
        AttackWarningGeometry.isReachable(
          triangle, from: enemy.position, floors: DungeonLayout.floors, obstacles: obstacles,
          radius: DuelArena.radius),
        "the actual indexed render geometry retains its interior certificate")
    }
    #expect(warning.position == [0, 0.004, 0] && warning.orientation == simd_quatf())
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
