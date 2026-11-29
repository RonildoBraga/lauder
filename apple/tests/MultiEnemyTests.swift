import Testing
import simd

@testable import Lauder

struct MultiEnemyTests {
  @Test func oneSlashCanHitBothTargetsOnceWithoutReplayingOnLaterTicks() {
    var duel = DuelSimulation(
      heroPosition: [0, 0], obstacles: [], enemyEnabled: false,
      endsOnEnemyDefeat: false)
    duel.beginEncounter(at: [-0.8, -1], leash: 20, firstAttack: .sweep, id: 0)
    duel.beginEncounter(at: [0.8, -1], leash: 20, firstAttack: .thrust, id: 1)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<60 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(duel.opponents.count == 2 && duel.hitsLanded == 2)
    #expect(duel.opponents.allSatisfy { $0.fighter.health == DuelSimulation.enemyMaxHealth - 24 })
  }

  @Test func overlappingOpponentsHaveIndependentActionsAndCanKillTheCarelessHero() {
    var duel = DuelSimulation(
      heroPosition: [0, 1.4], obstacles: [], enemyEnabled: false,
      endsOnEnemyDefeat: false)
    duel.beginEncounter(at: [-1, 0], leash: 20, firstAttack: .sweep, id: 0)
    duel.beginEncounter(at: [1, 0], leash: 20, firstAttack: .thrust, id: 1)
    for _ in 0..<2400 where duel.outcome == .fighting {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      if duel.opponents.count == 2 {
        #expect(
          simd_distance(duel.opponents[0].fighter.position, duel.opponents[1].fighter.position)
            >= DuelArena.radius * 2 - 0.0001)
      }
    }
    #expect(Set(duel.opponentAttackCounts.keys) == [0, 1])
    #expect(duel.outcome == .lost && duel.hero.health == 0 && duel.hitsTaken >= 2)
  }

  @Test func nearbyHorizontalCoordinatesOnDifferentFloorsCannotHitOrFocusThroughTheSlab() {
    var duel = DuelSimulation(
      heroPosition: [-3, -1.5],
      heroLocation: DuelLocation(level: .upper), enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [-3, -2.4], leash: 20, firstAttack: .sweep, id: 0)
    duel.step(.init(attackPressed: true, focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<90 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(!duel.isFocused && duel.hitsLanded == 0 && duel.hitsTaken == 0)
    #expect(
      duel.hero.health == 100 && duel.opponents[0].fighter.health == DuelSimulation.enemyMaxHealth)
  }

  @Test func theSameLivingGuardActuallyClimbsToTheHeroWithoutTeleportingOrResetting() throws {
    var duel = DuelSimulation(
      heroPosition: [-4, -3], heroLocation: DuelLocation(level: .upper),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [-2, -1.5], leash: 5.5, firstAttack: .sweep, id: 0)
    var sawRamp = false
    var reachedUpper = false
    var previousElevation: Float = 0
    for _ in 0..<2400 where duel.outcome == .fighting {
      duel.step(
        .init(guardHeld: true, focusPressed: duel.canFocusEnemy && !duel.isFocused),
        deltaTime: DuelSimulation.fixedStep)
      let enemy = try #require(duel.opponents.first).fighter
      let elevation = enemy.location.elevation(at: enemy.position)
      #expect(abs(elevation - previousElevation) < 0.08, "pursuit must walk the ramp continuously")
      #expect(enemy.health == DuelSimulation.enemyMaxHealth)
      previousElevation = elevation
      sawRamp = sawRamp || enemy.location.stair == 0
      if enemy.location.level == .upper && enemy.location.stair == nil {
        reachedUpper = true
        break
      }
    }
    #expect(sawRamp && reachedUpper && duel.outcome == .fighting)
  }

  @Test func bothRoomGuardsRemainAlertAsTheHeroCrossesTheHouse() throws {
    var run = DungeonRun()
    for point: SIMD2<Float> in [
      [3.2, 5.2], [3.2, 1.2], [0, 1.2], [-4, 1.2], [-4, -1.8], [-10.1, -1.8], [-11.5, -1.8],
    ] {
      for _ in 0..<2400 {
        let offset = point - run.hero.position
        if simd_length(offset) < 0.035 { break }
        run.step(
          .init(movement: simd_normalize(offset), sprintHeld: true),
          deltaTime: DuelSimulation.fixedStep)
      }
      try #require(
        simd_distance(run.hero.position, point) < 0.035 && run.outcome == .fighting,
        "route stalled at \(run.hero.position), toward \(point), health \(run.hero.health), opponents \(run.enemies)"
      )
    }
    #expect(Set(run.enemies.map(\.id)) == [0, 1])
    #expect(run.clearedEncounters.isEmpty && run.hero.health > 0)
    let before = run.enemies.map(\.fighter.position)
    for _ in 0..<60 { run.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(run.enemies.count == 2)
    #expect(
      zip(before, run.enemies).allSatisfy {
        simd_distance($0.0, $0.1.fighter.position) > 0.05
          || $0.1.fighter.action != nil
      })
    run.retry()
    #expect(run.enemies.isEmpty && run.clearedEncounters.isEmpty && run.hero.health == 100)
  }
}
