import Testing
import simd

@testable import Lauder

struct SealedInteriorTests {
  @Test func anUnalertedGuardStaysConcealedAcrossAnOpenDoorSightline() throws {
    var run = DungeonRun()
    for point: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2]] {
      try walk(&run, to: point)
    }
    #expect(
      run.simulation.hasClearPath(to: [0.2, 0.75]), "The real open doorway remains traversable")
    for _ in 0..<120 {
      run.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
      #expect(run.visibleEnemies.isEmpty && run.enemies.isEmpty)
      #expect(!run.isFocused && run.hero.health == DuelSimulation.heroMaxHealth)
    }
    try walk(&run, to: [0, 1.2])
    #expect(run.activeEncounter == 0 && !run.visibleEnemies.isEmpty)
  }

  @Test func aSealedGuardCannotBeFocusedOrHitButWalksToAnExposedDoorway() throws {
    var duel = DuelSimulation(
      heroPosition: [2.8, 0.75], heroYaw: Movement.yaw(towards: [-1, 0]),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.beginEncounter(at: [0.8, 0.75], leash: 5.5, firstAttack: .sweep, id: 7)
    let initial = try #require(duel.opponents.first)
    #expect(duel.canEngage(initial.fighter) && duel.canFocusEnemy, "The flat control is unchanged")
    duel.useHouse(shortcutOpen: false)
    #expect(!duel.canEngage(initial.fighter) && !duel.canFocusEnemy)
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(!duel.isFocused)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<42 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    let sealed = try #require(duel.opponents.first)
    #expect(!duel.canEngage(sealed.fighter))
    #expect(sealed.id == initial.id && sealed.fighter.position.x > initial.fighter.position.x)
    #expect(sealed.fighter.health == initial.fighter.health && duel.hitsLanded == 0)
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth && duel.hitsTaken == 0)

    var exposed = false
    var warnedAttack = false
    for _ in 0..<600 where !warnedAttack {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      let opponent = try #require(duel.opponents.first)
      exposed = exposed || duel.canEngage(opponent.fighter)
      if let action = opponent.fighter.action {
        #expect(exposed && duel.canEngage(opponent.fighter))
        #expect(action.phase == .windup && action.elapsed <= DuelSimulation.fixedStep * 1.01)
        warnedAttack = true
      }
    }
    #expect(exposed && warnedAttack)
  }

  @Test func retreatingDoesNotResetAnInjuredGuardOrReplayItsConcealedLunge() throws {
    var duel = DuelSimulation(
      heroPosition: [0.2, 0.75], heroYaw: Movement.yaw(towards: [-1, 0]),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [-0.7, 0.75], leash: 5.5, firstAttack: .thrust, id: 11)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<180 where duel.opponents.first?.fighter.action == nil {
      duel.step(.init(guardHeld: true), deltaTime: DuelSimulation.fixedStep)
    }
    let warned = try #require(duel.opponents.first)
    let accepted = try #require(warned.fighter.action)
    #expect(accepted.kind == .thrust && accepted.phase == .windup)
    #expect(duel.hitsLanded == 1 && warned.fighter.health == DuelSimulation.enemyMaxHealth - 24)
    for _ in 0..<180 where duel.hero.position.x < 3.5 {
      duel.step(.init(movement: [1, 0], sprintHeld: true), deltaTime: DuelSimulation.fixedStep)
    }
    try #require(duel.hero.position.x >= 3.5 && duel.outcome == .fighting)
    let hidden = try #require(duel.opponents.first)
    let before = try #require(hidden.fighter.action)
    try #require(!duel.canEngage(hidden.fighter))
    let health = duel.hero.health
    for _ in 0..<120 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      let opponent = try #require(duel.opponents.first)
      #expect(opponent.id == warned.id && opponent.fighter.health == warned.fighter.health)
      #expect(opponent.fighter.position == hidden.fighter.position)
      #expect(duel.hero.health == health, "A sealed lunge must not emerge as an unannounced hit")
    }
    let recovering = try #require(duel.opponents.first?.fighter.action)
    #expect(recovering.elapsed > before.elapsed && recovering.phase == .recovery)
    #expect(recovering.direction == accepted.direction)
    var emerged = false
    for _ in 0..<600 where !emerged {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      let opponent = try #require(duel.opponents.first)
      #expect(opponent.id == warned.id && opponent.fighter.health == warned.fighter.health)
      emerged = duel.canEngage(opponent.fighter)
    }
    #expect(emerged && duel.outcome == .fighting)
  }

  @Test(arguments: [Float(2.05), 2.15, 2.25, 2.35], [Float(0.3), 0.75, 1.2])
  func anOverlappingDoorwayHeroCannotBeBlockedByAnInvisibleGuard(
    heroX: Float, guardZ: Float
  ) throws {
    var duel = DuelSimulation(
      heroPosition: [heroX, 0.75], heroYaw: Movement.yaw(towards: [-1, 0]),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [-0.5, guardZ], leash: 5.5, firstAttack: .sweep, id: 7)
    #expect(duel.heroInsideBuilding && duel.canEngage(duel.enemy) && duel.canFocusEnemy)
    var warned = false
    for _ in 0..<600 where !warned {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      if let action = duel.enemy.action {
        #expect(duel.canEngage(duel.enemy) && action.phase == .windup)
        warned = true
      }
    }
    #expect(warned && duel.enemy.health == DuelSimulation.enemyMaxHealth)
  }

  @Test func aSmallStepAcrossTheDoorCentreDoesNotEraseAnAcceptedSweep() throws {
    for heroX: Float in [1.6, 1.9] {
      var duel = DuelSimulation(
        heroPosition: [heroX, 0.75], heroYaw: Movement.yaw(towards: [-1, 0]),
        enemyEnabled: false, endsOnEnemyDefeat: false)
      duel.useHouse(shortcutOpen: false)
      duel.beginEncounter(at: [heroX - 1.7, 0.75], leash: 5.5, firstAttack: .sweep, id: 9)
      for _ in 0..<600 where duel.enemy.action == nil {
        duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      }
      let action = try #require(duel.enemy.action)
      try #require(action.kind == .sweep && action.phase == .windup)
      for _ in 0..<9 {
        duel.step(.init(movement: [1, 0]), deltaTime: DuelSimulation.fixedStep)
      }
      #expect(abs(duel.hero.position.x - (heroX + 0.21)) < 0.001)
      #expect(duel.heroInsideBuilding && duel.canEngage(duel.enemy))
      for _ in 0..<180 where duel.hitsTaken == 0 {
        duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      }
      #expect(duel.hitsTaken == 1 && duel.hero.health == 60)
    }
  }

  private func walk(_ run: inout DungeonRun, to point: SIMD2<Float>) throws {
    for _ in 0..<2400 {
      let offset = point - run.hero.position
      if simd_length(offset) < 0.035 { break }
      run.step(
        .init(movement: simd_normalize(offset), sprintHeld: true),
        deltaTime: DuelSimulation.fixedStep)
    }
    try #require(simd_distance(run.hero.position, point) < 0.035 && run.outcome == .fighting)
  }
}
