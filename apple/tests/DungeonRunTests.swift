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

  @Test func leavingTheRoomKeepsTheSameInjuredPursuerAndDoesNotHealEitherActor() throws {
    var run = DungeonRun()
    try approachFirstRoom(&run)
    try receiveOneHit(&run)
    try landOneCounter(&run)
    let enemyHealth = try #require(run.enemy).health
    let heroHealth = run.hero.health
    try #require(enemyHealth < DuelSimulation.enemyMaxHealth)
    for point: SIMD2<Float> in [[0.8, 1.2], [3.5, 1.2], [5, 6]] {
      try walk(&run, to: point, sprinting: true)
    }
    #expect(run.activeEncounter == 0 && run.enemy?.health == enemyHealth)
    #expect(run.hero.health <= heroHealth && run.clearedEncounters.isEmpty)
    let start = try #require(run.enemy).position
    advance(&run, seconds: 1)
    #expect(run.activeEncounter == 0 && run.enemy?.health == enemyHealth)
    #expect(simd_distance(try #require(run.enemy).position, start) > 0.5)
    #expect(run.clearedEncounters.isEmpty && run.outcome == .fighting)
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

  @Test func oldStairSitesRemainFlatWalkableAndInterruptionDoesNotMoveTheHero() {
    for start: SIMD2<Float> in [[0.8, -0.5], [-15, -0.2]] {
      var duel = DuelSimulation(heroPosition: start, enemyEnabled: false, endsOnEnemyDefeat: false)
      duel.useHouse(shortcutOpen: true)
      for _ in 0..<120 { duel.step(.init(movement: [0, -1]), deltaTime: 1 / 120) }
      #expect(duel.hero.position.y < start.y - 2)
      #expect(duel.hero.location.level == .ground && duel.hero.location.stair == nil)
      #expect(duel.hero.location.elevation(at: duel.hero.position) == 0)
      let position = duel.hero.position
      duel.interrupt()
      for _ in 0..<30 { duel.step(.neutral, deltaTime: 1 / 120) }
      #expect(duel.hero.position == position && duel.hero.action == nil)
    }
  }

  private func approachFirstRoom(_ run: inout DungeonRun, enter: Bool = true) throws {
    for point: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2]] { try walk(&run, to: point) }
    if enter { try walk(&run, to: DungeonLayout.firstEntry) }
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
