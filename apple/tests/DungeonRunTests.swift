import Testing
import simd

@testable import Lauder

struct DungeonRunTests {
  @Test func courtyardOffersTwoRealRoutesWithoutEnteringTheHouse() throws {
    for southern in [false, true] {
      var run = DungeonRun()
      let z: Float = southern ? -9 : 5
      for point: SIMD2<Float> in [[5, z], [-22, z], [-22, -9.5]] {
        try walk(&run, to: point)
      }
      #expect(run.currentLevel == .ground && !run.isOnStairs)
      #expect(run.activeEncounter == nil && run.clearedEncounters.isEmpty)
      #expect(run.outcome == .fighting && run.hero.health == 100)
      #expect(!run.shortcutOpen, "going around the house cannot unlock its inside service latch")
    }
  }

  @Test func slowAndFixedCallsObserveTheSameEntranceAndFreshFocusEdge() throws {
    var slow = DungeonRun()
    try approachFirstRoom(&slow, enter: false)
    try walk(&slow, to: [1.7, 1.2])
    #expect(slow.activeEncounter == nil)
    var fixed = slow
    let command = DuelCommand(movement: [-1, 0], focusPressed: true)
    slow.step(command, deltaTime: 0.25)
    for tick in 0..<30 {
      var input = command
      input.focusPressed = tick == 0
      fixed.step(input, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(slow.activeEncounter == 0 && fixed.activeEncounter == 0)
    #expect(!slow.isFocused && !fixed.isFocused)
    #expect(simd_distance(slow.hero.position, fixed.hero.position) < 0.0001)
    #expect(abs(slow.simulation.elapsed - fixed.simulation.elapsed) < 0.0001)
    #expect(slow.takeEvents() == fixed.takeEvents())
  }

  @Test(arguments: [0, 1])
  func stairsAreSolidDuringAnEncounterRatherThanFreezingAnAttack(stairIndex: Int) throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    if stairIndex == 1 {
      try defeatActiveEnemy(&run)
      advance(&run, seconds: 0.7)
      try walkToLivingRoom(&run)
      try walk(&run, to: [-12.5, 0.4])
    }
    let stair = DungeonLayout.stairs[stairIndex]
    try walk(&run, to: stair.start - stair.direction * 0.6)
    let encounter = try #require(run.activeEncounter)
    let health = try #require(run.enemy).health
    let cleared = run.clearedEncounters
    let elapsed = run.simulation.elapsed
    for screen: SIMD2<Float> in [[0, 1], [1, 0]] {
      let direction = Movement.direction(for: screen, cameraOffset: [1, 1, 1])
      for _ in 0..<30 {
        run.step(.init(movement: [direction.x, direction.z]), deltaTime: 1 / 120)
      }
    }
    #expect(!run.isOnStairs && run.currentLevel == .ground && run.heroElevation == 0)
    #expect(run.hero.position.y >= stair.start.y + DuelArena.radius)
    #expect(run.activeEncounter == encounter && run.enemy?.health == health)
    #expect(run.clearedEncounters == cleared && run.outcome == .fighting)
    #expect(run.objective == "Stairs blocked: fight or retreat.")
    #expect(run.simulation.elapsed > elapsed + 0.49, "blocked stairs cannot freeze combat")
  }

  @Test(arguments: [Float(-1), Float(1)])
  func screenCardinalMovementEntersAndReturnsThroughBothStairs(side: Float) throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try traverseWithScreenCardinal(&run, stair: DungeonLayout.stairs[0], from: .ground, side: side)
    try traverseWithScreenCardinal(&run, stair: DungeonLayout.stairs[0], from: .upper, side: side)
    try walkToLivingRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try walk(&run, to: [-12.5, 0.4])
    try traverseWithScreenCardinal(&run, stair: DungeonLayout.stairs[1], from: .ground, side: side)
    try traverseWithScreenCardinal(&run, stair: DungeonLayout.stairs[1], from: .cellar, side: side)
    #expect(run.currentLevel == .ground && run.visitedLevels == [.ground, .upper, .cellar])
  }

  @Test func stairEntryKeepsItsFloorLandingAndDirectionGuards() {
    for stair in DungeonLayout.stairs {
      for source in [stair.from, stair.to] {
        let endpoint = source == stair.from ? stair.start : stair.end
        let inward = source == stair.from ? stair.direction : -stair.direction
        let side = SIMD2<Float>(-inward.y, inward.x)
        let landing = endpoint - inward * 0.42
        #expect(stair.entry(from: source, at: landing, movement: inward))
        for movement in [SIMD2<Float>.zero, side, -side, -inward, side * 0.8 + inward * 0.6] {
          #expect(!stair.entry(from: source, at: landing, movement: movement))
        }
        #expect(!stair.entry(from: source, at: endpoint - inward, movement: inward))
        #expect(
          !stair.entry(from: source, at: landing + side * stair.width / 2, movement: inward))
        for otherLevel in DungeonLayout.Level.allCases where otherLevel != source {
          // The opposite floor may enter only through its own endpoint.
          #expect(!stair.entry(from: otherLevel, at: landing, movement: inward))
        }
      }
    }
  }

  @Test func upperStairTraversalIsContinuousReversibleAndFloorIsolated() throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try walk(&run, to: [0.8, 0.1])
    var previousHeight = run.heroElevation
    for _ in 0..<600 {
      run.step(.init(movement: [0, -1]), deltaTime: 1 / 120)
      #expect(abs(run.heroElevation - previousHeight) < 0.03, "no stair teleport or height pop")
      previousHeight = run.heroElevation
      if run.currentLevel == .upper && !run.isOnStairs { break }
    }
    try #require(run.currentLevel == .upper && !run.isOnStairs)
    #expect(run.heroElevation == 3 && run.visitedLevels == [.ground, .upper])
    try walk(&run, to: DungeonLayout.upperDiscovery)
    #expect(run.shortcutOpen)
    for _ in 0..<120 {
      run.step(.init(attackPressed: true, focusPressed: true), deltaTime: 1 / 120)
    }
    #expect(run.enemy == nil && run.visibleEnemy == nil && !run.isFocused)
    #expect(run.simulation.hitsLanded == 7 && run.simulation.hitsTaken == 0)
    try walk(&run, to: [0.8, -4.55])
    try walk(&run, to: [0.8, 0.1])
    #expect(run.currentLevel == .ground && !run.isOnStairs && run.heroElevation == 0)
  }

  @Test func lateralHoleCrossingsStayBlockedOnEachStorey() {
    for (level, stair): (DungeonLayout.Level, DungeonLayout.Stair) in [
      (.ground, DungeonLayout.stairs[1]), (.upper, DungeonLayout.stairs[0]),
    ] {
      let motion = PartyMotion(
        radius: DuelArena.radius,
        obstacles: DungeonLayout.obstacles(shortcutOpen: true, level: level))
      let middle = (stair.start + stair.end) / 2
      let start = middle + SIMD2<Float>(1.6, 0)
      let resolved = motion.resolve(start: start, delta: [-2.5, 0])
      #expect(resolved.x >= stair.corridor.maximum.x + DuelArena.radius)
      #expect(!stair.corridor.contains(resolved))
      #expect(!motion.canTraverse(from: start, to: middle))
    }
  }

  @Test func aHalfClimbedRampCanStopSurviveInterruptionAndReverseWithoutChangingFloors() throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try walk(&run, to: [0.8, 0.1])
    try walk(&run, to: [0.8, -2])
    try #require(run.isOnStairs && run.currentLevel == .ground)
    let position = run.hero.position
    let elevation = run.heroElevation
    #expect(elevation > 0 && elevation < 3 && run.visibilityLevel == .ground)
    run.interrupt()
    for _ in 0..<30 {
      run.step(
        .init(attackPressed: true, dodgePressed: true, focusPressed: true), deltaTime: 1 / 120)
    }
    #expect(run.hero.position == position && run.heroElevation == elevation)
    #expect(run.hero.action == nil && !run.isFocused && run.visitedLevels == [.ground])
    try walk(&run, to: [0.8, 0.1])
    #expect(!run.isOnStairs && run.currentLevel == .ground && run.heroElevation == 0)
  }

  @Test(arguments: [DuelAction.Kind.slash, .dodge])
  func stairHandoffDiscardsLateRecoveryCombatBuffers(kind: DuelAction.Kind) throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try walk(&run, to: [0.8, 0.1])
    advance(&run, seconds: 3)
    try #require(run.hero.stamina == DuelSimulation.maxStamina)

    // Dodge into the blocked stair footprint. Its owed recovery keeps this on the ground;
    // buffer a sideways action only in the real late-recovery window, never inject state.
    run.step(.init(movement: [0, -1], dodgePressed: true), deltaTime: DuelSimulation.fixedStep)
    while let action = run.hero.action, action.duration - action.elapsed > 0.08 {
      run.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    let recovering = try #require(run.hero.action)
    #expect(recovering.kind == .dodge && recovering.phase == .recovery)
    run.step(
      .init(movement: [1, 0], attackPressed: kind == .slash, dodgePressed: kind == .dodge),
      deltaTime: DuelSimulation.fixedStep)
    while run.hero.action != nil { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(!run.isOnStairs && run.currentLevel == .ground)

    let stamina = run.hero.stamina
    let x = run.hero.position.x
    _ = run.takeEvents()
    run.step(.init(movement: [0, -1]), deltaTime: DuelSimulation.fixedStep)
    #expect(run.isOnStairs && run.hero.action == nil)
    #expect(run.hero.stamina == stamina, "a discarded action must not spend stamina")
    #expect(run.hero.position.x == x, "a buffered sideways dodge cannot leave the ramp")
    #expect(run.takeEvents().isEmpty, "no delayed swing is presented on stair entry")
    for _ in 0..<30 {
      run.step(.init(movement: [0, -1]), deltaTime: DuelSimulation.fixedStep)
      #expect(run.hero.action == nil && run.hero.position.x == x)
      #expect(run.hero.stamina >= stamina)
    }
  }

  @Test func cellarRecoveryUsesTheOccupiedFloorAndDeathRetryKeepsOnlyTheShortcut() throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try receiveOneHit(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    try walkToLivingRoom(&run)
    try defeatActiveEnemy(&run)
    advance(&run, seconds: 0.7)
    let injuredHealth = run.hero.health
    try #require(injuredHealth < 100)
    try walk(&run, to: DungeonLayout.secondEntry)
    try walk(&run, to: DungeonLayout.healingPosition)
    #expect(
      !run.healingUsed && !run.suppliesRecovered && run.hero.health == injuredHealth,
      "no package or healing pickup through a floor")
    for point: SIMD2<Float> in [[-12.5, 0.4], [-15, 0.4], [-15, -5.45]] {
      try walk(&run, to: point)
    }
    #expect(run.currentLevel == .cellar && run.heroElevation == -3 && !run.isOnStairs)
    #expect(run.enemy == nil && run.visibleEnemy == nil)
    _ = run.takeEvents()
    try walk(&run, to: DungeonLayout.healingPosition)
    #expect(
      run.suppliesRecovered && run.healingUsed && run.hero.health == min(100, injuredHealth + 40))
    #expect(run.takeEvents().contains { if case .healed = $0 { true } else { false } })
    try walk(&run, to: [-15, -5.45])
    try walk(&run, to: [-15, 0.4])
    #expect(run.currentLevel == .ground && !run.isOnStairs)
    try walk(&run, to: [-17, 0.4])
    try walk(&run, to: [-17, -3])
    #expect(run.shortcutOpen)
    run.retry()
    #expect(run.shortcutOpen && run.currentLevel == .ground && run.heroElevation == 0)
    #expect(run.visitedLevels == [.ground] && !run.suppliesRecovered && !run.healingUsed)
    #expect(run.clearedEncounters.isEmpty && run.hero.health == 100)
    run.restart()
    #expect(!run.shortcutOpen && run.visitedLevels == [.ground])
  }

  @Test func retreatReleasesARecoveredSentryWithoutBankingDamageOrClearingTheRoom() throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try receiveOneHit(&run)
    try landOneCounter(&run)
    try #require(run.enemy!.health < DuelSimulation.enemyMaxHealth)
    for point: SIMD2<Float> in [[0.8, 1.2], [3.5, 1.2], [5, 6]] {
      try walk(&run, to: point, sprinting: true)
    }
    for _ in 0..<1200 where run.activeEncounter != nil {
      run.step(.neutral, deltaTime: 1 / 120)
    }
    try #require(run.activeEncounter == nil)
    #expect(run.clearedEncounters.isEmpty && !run.isFocused && run.outcome == .fighting)
    let retainedHealth = run.hero.health
    try approachFirstRoom(&run)
    #expect(run.activeEncounter == 0 && run.enemy?.health == DuelSimulation.enemyMaxHealth)
    #expect(run.hero.health == retainedHealth && run.simulation.hitsTaken > 0)
  }

  @Test func localEncounterAndFreeExplorationKeepTheSameCollisionAndClockOwner() {
    var exploration = DuelSimulation(
      heroPosition: [20, 20], enemyEnabled: false, endsOnEnemyDefeat: false)
    for _ in 0..<120 {
      exploration.step(.init(movement: [1, 0], focusPressed: true), deltaTime: 1 / 120)
    }
    #expect(exploration.hero.position.x > 22.7 && !exploration.isFocused)
    #expect(exploration.enemy.action == nil && exploration.hitsTaken == 0)
  }

  private func approachFirstRoom(_ run: inout DungeonRun, enter: Bool = true) throws {
    for point: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2]] { try walk(&run, to: point) }
    if enter { try walk(&run, to: DungeonLayout.firstEntry) }
  }

  private func walkToLivingRoom(_ run: inout DungeonRun) throws {
    for point: SIMD2<Float> in [[-4, -1.8], [-10.1, -1.8], DungeonLayout.secondEntry] {
      try walk(&run, to: point)
    }
  }

  private func traverseWithScreenCardinal(
    _ run: inout DungeonRun, stair: DungeonLayout.Stair, from source: DungeonLayout.Level,
    side: Float
  ) throws {
    let endpoint = source == stair.from ? stair.start : stair.end
    let inward = source == stair.from ? stair.direction : -stair.direction
    // An off-centre approach from the ordinary landing, not a state injection or exact-axis route.
    try walk(&run, to: endpoint - inward * 0.55 - SIMD2<Float>(side * 0.2, 0))
    let screen: SIMD2<Float> =
      source == stair.from
      ? (side < 0 ? [0, 1] : [1, 0]) : (side < 0 ? [-1, 0] : [0, -1])
    let direction = Movement.direction(for: screen, cameraOffset: [1, 1, 1])
    let command = DuelCommand(movement: [direction.x, direction.z])
    let destination = source == stair.from ? stair.to : stair.from
    var previousElevation = run.heroElevation
    var entered = false
    for _ in 0..<900 {
      run.step(command, deltaTime: DuelSimulation.fixedStep)
      entered = entered || run.isOnStairs
      #expect(abs(run.heroElevation - previousElevation) < 0.03)
      previousElevation = run.heroElevation
      if run.currentLevel == destination && !run.isOnStairs { break }
    }
    try #require(entered, "a screen-cardinal approach must not slide past the stair entrance")
    try #require(run.currentLevel == destination && !run.isOnStairs)
    #expect(run.heroElevation == DungeonLayout.level(destination).elevation)
  }

  private func walk(
    _ run: inout DungeonRun, to target: SIMD2<Float>, sprinting: Bool = false
  ) throws {
    for _ in 0..<2400 {
      let offset = target - run.hero.position
      if simd_length(offset) < 0.035 { return }
      run.step(
        .init(movement: simd_normalize(offset), sprintHeld: sprinting), deltaTime: 1 / 120)
      if run.outcome != .fighting { break }
    }
    try #require(
      simd_distance(run.hero.position, target) < 0.035,
      "authored path blocked at \(run.hero.position), towards \(target), level \(run.currentLevel)")
  }

  private func receiveOneHit(_ run: inout DungeonRun) throws {
    for _ in 0..<1200 where run.simulation.hitsTaken == 0 {
      run.step(.neutral, deltaTime: 1 / 120)
    }
    try #require(run.hero.health == 60)
  }

  private func landOneCounter(_ run: inout DungeonRun) throws {
    var retreating = false
    for tick in 0..<1800 where run.simulation.hitsLanded == 0 {
      run.step(counter(run, tick: tick, retreating: &retreating), deltaTime: 1 / 120)
    }
    try #require(run.simulation.hitsLanded > 0)
  }

  private func defeatActiveEnemy(_ run: inout DungeonRun) throws {
    let encounter = try #require(run.activeEncounter)
    var retreating = false
    for tick in 0..<7200 {
      if run.activeEncounter == nil {
        try #require(run.clearedEncounters.contains(encounter), "retreat is not a victory")
        return
      }
      run.step(counter(run, tick: tick, retreating: &retreating), deltaTime: 1 / 120)
      if run.outcome == .lost { break }
    }
    try #require(run.activeEncounter == nil && run.outcome == .fighting)
  }

  private func counter(_ run: DungeonRun, tick: Int, retreating: inout Bool) -> DuelCommand {
    if !run.isFocused { return .init(focusPressed: true) }
    let offset = run.simulation.enemy.position - run.hero.position
    let distance = simd_length(offset)
    if run.hero.stamina < 35 { retreating = true }
    if run.hero.stamina >= 80 { retreating = false }
    if retreating, run.simulation.enemy.action?.phase != .active {
      return simd_distance(run.hero.position, DungeonLayout.encounters[run.activeEncounter!].home)
        < 4
        ? .init(movement: -simd_normalize(offset)) : .neutral
    }
    if let action = run.simulation.enemy.action {
      if action.phase == .active || (action.phase == .windup && action.phaseProgress > 0.55) {
        return .init(guardHeld: true)
      }
      if action.phase == .recovery, action.duration - action.elapsed > 0.4,
        run.hero.action == nil, distance <= 2.1
      {
        return .init(attackPressed: tick.isMultiple(of: 2))
      }
    }
    return distance > 1.8 ? .init(movement: simd_normalize(offset)) : .neutral
  }

  private func advance(_ run: inout DungeonRun, seconds: Float) {
    for _ in 0..<Int(seconds * 120) { run.step(.neutral, deltaTime: 1 / 120) }
  }
}
