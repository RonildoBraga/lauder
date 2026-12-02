import Testing
import simd

@testable import Lauder

struct MissionRulesTests {
  @Test func upstairsOpensTheExistingRearDoorOnceWithoutChangingFloorAuthority() throws {
    var run = try MissionTestRoute.unlockedRun()
    #expect(run.shortcutOpen && run.currentLevel == .upper && !run.isOnStairs)
    #expect(!run.suppliesRecovered && !run.healingUsed && run.clearedEncounters == [0])
    #expect(run.takeEvents().filter { $0 == .shortcutOpened }.count == 1)
    let westShell = try #require(
      DungeonLayout.level(.upper).walls.filter { $0.role == .shell }.min {
        $0.bounds.minimum.x < $1.bounds.minimum.x
      })
    let beyondUpperWall = SIMD2<Float>(
      westShell.bounds.minimum.x - DuelArena.radius, run.hero.position.y)
    #expect(!run.simulation.hasClearPath(to: beyondUpperWall), "upper walls remain solid")
    for _ in 0..<60 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(!run.takeEvents().contains(.shortcutOpened))
    try MissionTestRoute.enterRearService(&run)
    #expect(run.currentLevel == .ground && run.activeEncounter == nil)
    #expect(run.clearedEncounters == [0], "the optional detour avoids the living-room fight")
  }

  @Test func aFullHealthPackagePickupIsOnceOnlyAndLeavesTheMedicalSupplyAvailable() throws {
    var run = try MissionTestRoute.unlockedRun()
    _ = run.takeEvents()
    try MissionTestRoute.recoverSupplies(&run)
    #expect(run.suppliesRecovered && !run.healingUsed && run.hero.health == 100)
    #expect(run.currentLevel == .cellar && run.activeEncounter == nil)
    let pickup = run.takeEvents()
    #expect(pickup.filter { $0 == .suppliesRecovered }.count == 1)
    #expect(!pickup.contains { if case .healed = $0 { true } else { false } })
    try MissionTestRoute.walk(&run, to: [-12.5, -5.65], avoidingCombat: true)
    try MissionTestRoute.walk(&run, to: DungeonLayout.suppliesPosition, avoidingCombat: true)
    #expect(run.takeEvents().isEmpty)
    #expect(!run.healingUsed && run.hero.health == 100)
  }

  @Test func upstairsMedicineAtFullHealthDoesNotConsumeItOrRecoverCellarSupplies() throws {
    var run = try MissionTestRoute.unlockedRun()
    _ = run.takeEvents()
    try MissionTestRoute.walk(&run, to: DungeonLayout.healingPosition, avoidingCombat: true)
    #expect(run.currentLevel == .upper && !run.healingUsed && !run.suppliesRecovered)
    #expect(run.hero.health == 100 && run.takeEvents().isEmpty)
  }

  @Test func anInjuredPlayerMustReachTheUpperFloorForTheOneUseRecovery() throws {
    var run = DungeonRun()
    for point: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2], DungeonLayout.firstEntry] {
      try MissionTestRoute.walk(&run, to: point)
    }
    for _ in 0..<1800 where run.simulation.hitsTaken == 0 {
      run.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    try #require(run.hero.health == 60)
    try MissionTestRoute.defeatActiveEnemy(&run)
    let injured = run.hero.health
    for point: SIMD2<Float> in [[-4, -1.8], [-8.5, -1.8], DungeonLayout.healingPosition] {
      try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
    }
    _ = run.takeEvents()
    for _ in 0..<60 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(run.currentLevel == .ground && run.hero.health == injured && !run.healingUsed)
    #expect(
      !run.suppliesRecovered && run.takeEvents().isEmpty, "no recovery through the upper slab")
    for point: SIMD2<Float> in [[-8.5, -1.8], [-4, -1.8]] {
      try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
    }
    try MissionTestRoute.enterUpper(&run)
    _ = run.takeEvents()
    try MissionTestRoute.walk(&run, to: DungeonLayout.healingPosition, avoidingCombat: true)
    #expect(run.currentLevel == .upper && run.healingUsed && !run.suppliesRecovered)
    #expect(run.hero.health == min(100, injured + 40))
    #expect(run.takeEvents().filter { if case .healed = $0 { true } else { false } }.count == 1)
    for _ in 0..<90 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(run.takeEvents().isEmpty)
    run.retry()
    #expect(!run.healingUsed && !run.suppliesRecovered && run.hero.health == 100)
  }

  @Test func anEmptyHandedExitCannotWinAndTheClosedRearDoorRemainsSolid() throws {
    var run = DungeonRun()
    for point: SIMD2<Float> in [[5, 5], [-22, 5], DungeonLayout.exitPosition, [-20, -3]] {
      try MissionTestRoute.walk(&run, to: point, avoidingCombat: true)
    }
    #expect(run.outcome == .fighting && !run.suppliesRecovered && !run.shortcutOpen)
    for _ in 0..<240 {
      run.step(.init(movement: [1, 0]), deltaTime: DuelSimulation.fixedStep)
    }
    #expect(run.hero.position.x <= -18.3 - DuelArena.radius)
    #expect(run.activeEncounter == nil && !run.shortcutOpen)
  }

  @Test func rearApproachPreviewsAndAlertsTheLocalGuardWithoutAForcedEncounterOrder() throws {
    var run = try MissionTestRoute.unlockedRun()
    run.retry()
    try MissionTestRoute.enterRearService(&run)
    #expect(run.clearedEncounters.isEmpty && run.activeEncounter == nil)
    try MissionTestRoute.walk(&run, to: [-15, 1.2], avoidingCombat: true)
    try MissionTestRoute.walk(&run, to: [-13, 1.2], avoidingCombat: true)
    #expect(run.visibleEnemy?.position == DungeonLayout.encounters[1].home)
    _ = run.takeEvents()
    try MissionTestRoute.walk(&run, to: [-13, 0.4])
    #expect(run.activeEncounter == 1 && run.clearedEncounters.isEmpty)
    #expect(run.takeEvents().filter { $0 == .encounterStarted(1) }.count == 1)
    try MissionTestRoute.walk(&run, to: [-15, 0.4], sprinting: true)
    for _ in 0..<30 {
      run.step(.init(movement: [0, -1]), deltaTime: DuelSimulation.fixedStep)
    }
    #expect(run.activeEncounter == 1 && run.isOnStairs && run.currentLevel == .ground)
    #expect(run.hero.position.y < -0.2 + DuelArena.radius)
  }

  @Test func deathRetryRetainsTheDoorAndAllowsAZeroKillMissionWithoutTheUpperChecklist() throws {
    var run = try MissionTestRoute.unlockedRun()
    try MissionTestRoute.recoverSupplies(&run)
    try MissionTestRoute.returnFromCellar(&run)
    try MissionTestRoute.walk(&run, to: [-15, 1.2], avoidingCombat: true)
    try MissionTestRoute.walk(&run, to: [-13, 1.2], avoidingCombat: true)
    try MissionTestRoute.walk(&run, to: [-13, 0.4])
    for _ in 0..<2400 where run.outcome == .fighting {
      run.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    try #require(run.outcome == .lost)
    #expect(run.suppliesRecovered && run.shortcutOpen)
    run.retry()
    #expect(!run.suppliesRecovered && !run.healingUsed && run.shortcutOpen)
    #expect(run.clearedEncounters.isEmpty && run.visitedLevels == [.ground])
    try MissionTestRoute.recoverSupplies(&run)
    #expect(run.clearedEncounters.isEmpty && run.visitedLevels == [.ground, .cellar])
    #expect(run.hero.health == 100 && run.suppliesRecovered && !run.healingUsed)
    try MissionTestRoute.returnOutside(&run)
    #expect(run.outcome == .won && run.clearedEncounters.isEmpty)
    run.restart()
    #expect(!run.shortcutOpen && !run.suppliesRecovered && !run.healingUsed)
    #expect(run.currentLevel == .ground && run.visitedLevels == [.ground])
  }

  @Test func collectingThePackageDoesNotConsumeHealingNeededAfterALaterInjury() throws {
    var run = try MissionTestRoute.unlockedRun()
    run.retry()
    try MissionTestRoute.recoverSupplies(&run)
    try MissionTestRoute.returnFromCellar(&run)
    for point: SIMD2<Float> in [
      [-17, 0.4], [-17, -3], [-20, -3], [-20, 5.2], [3.2, 5.2], [3.2, 1.2],
      DungeonLayout.firstEntry,
    ] {
      try MissionTestRoute.walk(&run, to: point)
    }
    for _ in 0..<1800 where run.simulation.hitsTaken == 0 {
      run.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    try #require(run.hero.health == 60, "the workshop sweep supplies a real injury")
    try MissionTestRoute.defeatActiveEnemy(&run)
    try #require(run.activeEncounter == nil && run.outcome == .fighting)
    let injured = run.hero.health
    #expect(run.suppliesRecovered && !run.healingUsed && run.clearedEncounters == [0])
    try MissionTestRoute.enterUpper(&run)
    _ = run.takeEvents()
    try MissionTestRoute.walk(&run, to: DungeonLayout.healingPosition, avoidingCombat: true)
    #expect(run.suppliesRecovered && run.healingUsed && run.hero.health == min(100, injured + 40))
    let events = run.takeEvents()
    #expect(!events.contains(.suppliesRecovered))
    #expect(events.filter { if case .healed = $0 { true } else { false } }.count == 1)
    for _ in 0..<90 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(run.takeEvents().isEmpty)
  }

}

/// Shared rule/renderer fixtures use the actual mission routes and ordinary input only.
enum MissionTestRoute {
  static func enterUpper(_ run: inout DungeonRun) throws {
    try #require(run.currentLevel == .ground && run.activeEncounter == nil && !run.isOnStairs)
    for point: SIMD2<Float> in [[0.8, 0.1], [0.8, -4.55], [-3.5, -4.55]] {
      try walk(&run, to: point, avoidingCombat: true)
    }
    try #require(run.currentLevel == .upper && !run.isOnStairs)
  }

  static func unlockedRun() throws -> DungeonRun {
    var run = DungeonRun()
    for point: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2], DungeonLayout.firstEntry] {
      try walk(&run, to: point)
    }
    try defeatActiveEnemy(&run)
    for _ in 0..<90 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    for point: SIMD2<Float> in [[0.8, 0.1], [0.8, -4.55], [-3.5, -4.55]] {
      try walk(&run, to: point, avoidingCombat: true)
    }
    _ = run.takeEvents()
    try walk(&run, to: DungeonLayout.upperDiscovery, avoidingCombat: true)
    try #require(run.shortcutOpen && run.currentLevel == .upper && run.hero.health == 100)
    return run
  }

  static func enterRearService(_ run: inout DungeonRun) throws {
    try #require(run.shortcutOpen)
    if run.currentLevel == .upper {
      for point: SIMD2<Float> in [
        [-3.5, -4.55], [0.8, -4.55], [0.8, 0.1], [0.8, 1.2], [3.2, 1.2], [3.2, 5.2],
      ] {
        try walk(&run, to: point, avoidingCombat: true)
      }
    } else {
      try #require(run.currentLevel == .ground && run.activeEncounter == nil)
      try walk(&run, to: [5, 5.2], avoidingCombat: true)
    }
    for point: SIMD2<Float> in [[-20, 5.2], [-20, -3], [-17, -3], [-17, 0.4], [-15, 0.4]] {
      try walk(&run, to: point, avoidingCombat: true)
    }
  }

  static func enterCellar(_ run: inout DungeonRun) throws {
    try enterRearService(&run)
    try walk(&run, to: [-15, -5.65], avoidingCombat: true)
    try walk(&run, to: [-12.5, -5.65], avoidingCombat: true)
    try #require(run.currentLevel == .cellar)
  }

  static func recoverSupplies(_ run: inout DungeonRun) throws {
    try enterCellar(&run)
    try walk(&run, to: DungeonLayout.suppliesPosition, avoidingCombat: true)
    try #require(run.suppliesRecovered && run.currentLevel == .cellar)
  }

  static func returnFromCellar(_ run: inout DungeonRun) throws {
    for point: SIMD2<Float> in [[-12.5, -5.65], [-15, -5.65], [-15, 0.4]] {
      try walk(&run, to: point, avoidingCombat: true)
    }
    try #require(run.currentLevel == .ground && run.activeEncounter == nil)
  }

  static func returnOutside(_ run: inout DungeonRun) throws {
    try returnFromCellar(&run)
    for point: SIMD2<Float> in [[-17, 0.4], [-17, -3], [-20, -3]] {
      try walk(&run, to: point, avoidingCombat: true)
    }
    for _ in 0..<2400 where run.outcome == .fighting {
      run.step(
        .init(movement: simd_normalize(DungeonLayout.exitPosition - run.hero.position)),
        deltaTime: DuelSimulation.fixedStep)
    }
    try #require(run.outcome == .won && DungeonLayout.exitArea.contains(run.hero.position))
  }

  static func walk(
    _ run: inout DungeonRun, to target: SIMD2<Float>, avoidingCombat: Bool = false,
    sprinting: Bool = false
  ) throws {
    for _ in 0..<2400 {
      let offset = target - run.hero.position
      if simd_length(offset) < 0.035 { return }
      run.step(
        .init(movement: simd_normalize(offset), sprintHeld: sprinting),
        deltaTime: DuelSimulation.fixedStep)
      if avoidingCombat { #expect(run.activeEncounter == nil) }
      if run.outcome != .fighting { break }
    }
    try #require(
      simd_distance(run.hero.position, target) < 0.035,
      "mission route blocked at \(run.hero.position), towards \(target), level \(run.currentLevel)")
  }

  static func defeatActiveEnemy(_ run: inout DungeonRun) throws {
    let encounter = try #require(run.activeEncounter)
    var retreating = false
    for tick in 0..<7200 {
      if run.activeEncounter == nil {
        try #require(run.clearedEncounters.contains(encounter) && run.outcome == .fighting)
        return
      }
      let command: DuelCommand
      if !run.isFocused {
        command = .init(focusPressed: true)
      } else {
        let offset = run.simulation.enemy.position - run.hero.position
        let distance = simd_length(offset)
        if run.hero.stamina < 35 { retreating = true }
        if run.hero.stamina >= 80 { retreating = false }
        if retreating, run.simulation.enemy.action?.phase != .active {
          command =
            simd_distance(run.hero.position, DungeonLayout.encounters[encounter].home) < 4
            ? .init(movement: -simd_normalize(offset)) : .neutral
        } else if let action = run.simulation.enemy.action,
          action.phase == .active || (action.phase == .windup && action.phaseProgress > 0.55)
        {
          command = .init(guardHeld: true)
        } else if let action = run.simulation.enemy.action, action.phase == .recovery,
          action.duration - action.elapsed > 0.4, run.hero.action == nil, distance <= 2.1
        {
          command = .init(attackPressed: tick.isMultiple(of: 2))
        } else {
          command = distance > 1.8 ? .init(movement: simd_normalize(offset)) : .neutral
        }
      }
      run.step(command, deltaTime: DuelSimulation.fixedStep)
      if run.outcome == .lost { break }
    }
    try #require(run.activeEncounter == nil && run.outcome == .fighting)
  }
}
