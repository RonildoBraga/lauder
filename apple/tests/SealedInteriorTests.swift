import Testing
import simd

@testable import Lauder

struct SealedInteriorTests {
  @Test(arguments: [Float(-3.25), -15.25])
  func aWindowDoesNotGrantPassageFocusOrCombatThroughItsSill(x: Float) throws {
    var duel = DuelSimulation(
      heroPosition: [x, -7.8], heroYaw: Movement.yaw(towards: [0, 1]),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [x, -6.4], leash: 5.5, firstAttack: .sweep, id: 17)
    let guardFighter = try #require(duel.opponents.first?.fighter)
    #expect(!duel.heroInsideBuilding && !duel.canEngage(guardFighter))
    #expect(!duel.hasClearPath(to: guardFighter.position) && !duel.canFocusEnemy)
    #expect(!DungeonLayout.isExposedAtExteriorDoor(guardFighter.position, level: .ground))
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    #expect(!duel.isFocused)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<60 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth && duel.hitsTaken == 0)
    #expect(duel.enemy.health == guardFighter.health && duel.hitsLanded == 0)
  }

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

  @Test(arguments: [
    SIMD2<Float>(-2, -1.5), [-0.5, 0.75], [0, 0.3], [1, 0.75], [0.5, 1.2], [1.93, -0.01],
  ])
  func anEastJambAmbushProducesAVisibleWarnedHit(guardPosition: SIMD2<Float>) throws {
    try expectWarnedHit(heroPosition: [2.65, -0.25], guardPosition: guardPosition)
  }

  @Test(arguments: [Float(0.39), 0.5], [Float(-4), -3.8, -2.2, -2])
  func aWestJambAmbushProducesAVisibleWarnedHit(depth: Float, across: Float) throws {
    try expectWarnedHit(
      heroPosition: [-18.15 - depth, across], guardPosition: [-12.75, -3], shortcutOpen: true)
  }

  @Test func aFocusedHeroCanHitTheTouchingEastJambGuard() throws {
    var duel = DuelSimulation(
      heroPosition: [2.65, -0.25], enemyPosition: [1.93, -0.01],
      heroYaw: Movement.yaw(towards: [-0.72, 0.24]), endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    try #require(!duel.heroInsideBuilding && duel.canEngage(duel.enemy) && duel.canFocusEnemy)
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    try #require(duel.isFocused)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<100 where duel.hitsLanded == 0 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.hitsLanded == 1 && duel.enemy.health == DuelSimulation.enemyMaxHealth - 24)
  }

  @Test func thinDoorContactDoesNotPermitBodyTravelOrPierceScenery() {
    let space = DuelSpace.house(shortcutOpen: false)
    let motion = space.collision(at: .init())
    let hero = SIMD2<Float>(2.65, -0.25)
    let guardPosition = SIMD2<Float>(1.93, -0.01)
    #expect(!motion.canTraverse(from: hero, to: guardPosition))
    #expect(motion.hasClearSegment(from: hero, to: guardPosition))
    #expect(motion.hasClearSegment(from: guardPosition, to: hero))
    #expect(!motion.hasClearSegment(from: [2.65, -1], to: [1.93, -1]))
    #expect(!motion.hasClearSegment(from: [-18.54, -3], to: [-17.9, -3]))
    // The retired stair opening is now supported, unobstructed ground.
    #expect(motion.hasClearSegment(from: [-16.2, -3], to: [-13.8, -3]))
  }

  @Test func solidWallsAndTheClosedGateDoNotGrantCombatAccess() throws {
    for pair: (SIMD2<Float>, SIMD2<Float>) in [
      ([2.682, -3], [1.618, -3]), ([-18.54, -3], [-17.9, -3]),
    ] {
      var duel = DuelSimulation(
        heroPosition: pair.0, enemyPosition: pair.1,
        heroYaw: Movement.yaw(towards: pair.1 - pair.0), endsOnEnemyDefeat: false)
      duel.useHouse(shortcutOpen: false)
      #expect(!duel.canEngage(duel.enemy) && !duel.canFocusEnemy)
      duel.step(.init(attackPressed: true, focusPressed: true), deltaTime: DuelSimulation.fixedStep)
      for _ in 0..<60 {
        duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
        #expect(!duel.canEngage(duel.enemy) && duel.enemy.action == nil)
      }
      #expect(duel.hitsLanded == 0 && duel.hitsTaken == 0)
      #expect(duel.hero.health == DuelSimulation.heroMaxHealth)
      #expect(duel.enemy.health == DuelSimulation.enemyMaxHealth)
    }
  }

  @Test func anOffCentreSealedGuardBeyondBodyContactRemainsConcealed() {
    var duel = DuelSimulation(
      heroPosition: [-18.8, -4], enemyPosition: [-17.8, -4.14], endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: true)
    #expect(!duel.heroInsideBuilding)
    #expect(!duel.canEngage(duel.enemy) && !duel.canFocusEnemy)
  }

  @Test(arguments: [
    SIMD2<Float>(2.42, 0.15), [2.39, -0.05], [2.39, 0.35], [-18.57, -2.6],
  ])
  func aDoorwayLateralApproachKeepsExposureAndFocusUntilAWarnedHit(
    heroPosition: SIMD2<Float>
  ) throws {
    let guardPosition: SIMD2<Float> =
      heroPosition.x < 0 ? [-16.8, -0.6] : (heroPosition.x > 2.4 ? [-2, -1.5] : [-1, 0.75])
    var duel = DuelSimulation(
      heroPosition: heroPosition, enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: heroPosition.x < 0)
    duel.beginEncounter(at: guardPosition, leash: 5.5, firstAttack: .sweep, id: 7)
    try #require(!duel.heroInsideBuilding)
    var visible = duel.canEngage(duel.enemy)
    var changes = 0
    var focused = false
    var warned = false
    for _ in 0..<1200 where duel.hitsTaken == 0 {
      let command: DuelCommand =
        !focused && duel.canFocusEnemy ? .init(focusPressed: true) : .neutral
      duel.step(command, deltaTime: DuelSimulation.fixedStep)
      let nowVisible = duel.canEngage(duel.enemy)
      if nowVisible != visible { changes += 1 }
      visible = nowVisible
      if focused { #expect(duel.isFocused, "Doorway lateral motion must not drop Focus") }
      focused = focused || duel.isFocused
      if let action = duel.enemy.action, !warned {
        #expect(nowVisible && action.kind == .sweep && action.phase == .windup)
        warned = true
      }
    }
    #expect(changes <= 1 && visible && focused && warned)
    #expect(duel.hitsTaken == 1 && duel.hero.health == 60)
    #expect(duel.opponents.first?.id == 7 && duel.enemy.health == DuelSimulation.enemyMaxHealth)
  }

  @Test func doorwayHistoryBelongsToEachGuardAndClearsDeeperInside() throws {
    var duel = DuelSimulation(
      heroPosition: [2.42, 0.15], enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [1.62, 0.75], leash: 5.5, firstAttack: .sweep, id: 7)
    duel.beginEncounter(at: [-3, 1.2], leash: 5.5, firstAttack: .sweep, id: 8)
    let exposed = try #require(duel.opponents.first { $0.id == 7 })
    let sealed = try #require(duel.opponents.first { $0.id == 8 })
    #expect(exposed.fighter.doorwayExposed && duel.canEngage(exposed.fighter))
    #expect(!sealed.fighter.doorwayExposed && !duel.canEngage(sealed.fighter))
    duel.interrupt()
    duel.useHouse(shortcutOpen: true)
    #expect(duel.opponents.first { $0.id == 7 }?.fighter.doorwayExposed == true)
    duel.setObstacles(DuelArena.obstacles)
    #expect(duel.opponents.allSatisfy { !$0.fighter.doorwayExposed })

    // Being indoors does not grant an exposure latch: only actual portal history does.
    var inside = DuelSimulation(
      heroPosition: [-2, 1.2], enemyEnabled: false, endsOnEnemyDefeat: false)
    inside.useHouse(shortcutOpen: false)
    inside.beginEncounter(at: [1.62, 0.75], leash: 5.5, firstAttack: .sweep, id: 9)
    try #require(inside.heroInsideBuilding && inside.enemy.doorwayExposed)
    for _ in 0..<240 where inside.enemy.doorwayExposed {
      inside.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(!inside.enemy.doorwayExposed)
    #expect(
      !DungeonLayout.isExposedAtExteriorDoor(
        inside.enemy.position, level: .ground, retention: DuelSimulation.doorwayExposureClearance))
    #expect(inside.opponents.first?.id == 9 && inside.enemy.health == DuelSimulation.enemyMaxHealth)
  }

  @Test func exposureRetentionStaysLocalToRealGroundDoorways() {
    #expect(DungeonLayout.isExposedAtExteriorDoor([1.62, 0.75], level: .ground))
    #expect(!DungeonLayout.isExposedAtExteriorDoor([1.4, 0.75], level: .ground))
    #expect(
      DungeonLayout.isExposedAtExteriorDoor(
        [1.4, 0.75], level: .ground, retention: DuelSimulation.doorwayExposureClearance))
    for point: SIMD2<Float> in [[1.3, 0.75], [1.6, -3], [-17.4, -3]] {
      #expect(
        !DungeonLayout.isExposedAtExteriorDoor(
          point, level: .ground, retention: DuelSimulation.doorwayExposureClearance))
    }
    for level in [DungeonLayout.Level.upper, .cellar] {
      #expect(
        !DungeonLayout.isExposedAtExteriorDoor(
          [1.62, 0.75], level: level, retention: DuelSimulation.doorwayExposureClearance))
    }
  }

  @Test func touchingOutdoorCornerBodiesCanAttackInBothDirections() throws {
    let hero = SIMD2<Float>(2.39, 2.35)
    // The review's centimetre-rounded pair is 3 mm apart. Use the resolver's true contact
    // separation while preserving that same approach to the outside +Z corner.
    let guardPosition =
      hero + simd_normalize(SIMD2<Float>(2.24, 1.60) - hero)
      * (2 * DuelArena.radius + PartyMotion.skin)
    try expectWarnedHit(heroPosition: hero, guardPosition: guardPosition)
    var duel = DuelSimulation(
      heroPosition: hero, enemyPosition: guardPosition,
      heroYaw: Movement.yaw(towards: guardPosition - hero), endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    #expect(!DungeonLayout.interiorContains(guardPosition, level: .ground))
    #expect(!duel.hasClearPath(to: guardPosition))
    try #require(duel.canFocusEnemy)
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    try #require(duel.isFocused)
    duel.step(.init(attackPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<100 where duel.hitsLanded == 0 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.hitsLanded == 1 && duel.enemy.health == DuelSimulation.enemyMaxHealth - 24)
  }

  private func expectWarnedHit(
    heroPosition: SIMD2<Float>, guardPosition: SIMD2<Float>, shortcutOpen: Bool = false
  ) throws {
    var duel = DuelSimulation(
      heroPosition: heroPosition, heroYaw: Movement.yaw(towards: guardPosition - heroPosition),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: shortcutOpen)
    duel.beginEncounter(at: guardPosition, leash: 5.5, firstAttack: .sweep, id: 7)
    try #require(!duel.heroInsideBuilding)
    var warned = false
    var acceptedDirection: SIMD2<Float>?
    var previousElapsed: Float = 0
    for _ in 0..<1200 where duel.hitsTaken == 0 {
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
      let opponent = try #require(duel.opponents.first)
      #expect(opponent.id == 7 && opponent.fighter.health == DuelSimulation.enemyMaxHealth)
      if let action = opponent.fighter.action {
        #expect(duel.canEngage(opponent.fighter) && duel.canFocusEnemy)
        if !warned {
          #expect(action.kind == .sweep && action.phase == .windup)
          #expect(action.elapsed <= DuelSimulation.fixedStep * 1.01)
          acceptedDirection = action.direction
          warned = true
        }
        #expect(action.direction == acceptedDirection && action.elapsed >= previousElapsed)
        previousElapsed = action.elapsed
      }
    }
    #expect(warned && duel.hitsTaken == 1 && duel.hero.health == 60)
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
