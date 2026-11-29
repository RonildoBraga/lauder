import Testing
import simd

@testable import Lauder

struct DuelLungeTests {
  @Test func aClearLungeKeepsItsCommittedLineAndStopsForRecovery() throws {
    var duel = try preparedThrust()
    let accepted = try #require(duel.enemy.action)
    let origin = duel.enemy.position
    let yaw = duel.enemy.yaw
    let side = SIMD2(-accepted.direction.y, accepted.direction.x)
    var recoveryPosition: SIMD2<Float>?
    while let action = duel.enemy.action {
      #expect(action.direction == accepted.direction && duel.enemy.yaw == yaw)
      let travelled = duel.enemy.position - origin
      #expect(abs(simd_dot(travelled, side)) < 0.0001)
      #expect(simd_length(travelled) <= accepted.lungeDistance + 0.001)
      if action.phase == .windup { #expect(simd_length(travelled) < 0.0001) }
      if action.phase == .recovery {
        if let recoveryPosition {
          #expect(duel.enemy.position == recoveryPosition)
        } else {
          recoveryPosition = duel.enemy.position
        }
      }
      duel.step(.init(movement: side), deltaTime: DuelSimulation.fixedStep)
    }
    _ = try #require(recoveryPosition)
    #expect(abs(simd_distance(origin, duel.enemy.position) - accepted.lungeDistance) < 0.001)
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth)
  }

  @Test(arguments: [Float(1) / 120, Float(1) / 60, 0.1, 0.25])
  func aLungeRespectsTheOccupiedBodyAndCanResolveOnlyOneHit(frameTime: Float) throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    var minimumGap = simd_distance(duel.hero.position, duel.enemy.position)
    while duel.enemy.action != nil {
      duel.step(.neutral, deltaTime: frameTime)
      let gap = simd_distance(duel.hero.position, duel.enemy.position)
      #expect(gap >= DuelArena.radius * 2)
      minimumGap = min(minimumGap, gap)
    }
    #expect(duel.hitsTaken == 1)
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth - action.profile.damage)
    #expect(simd_distance(duel.hero.position, duel.enemy.position) >= DuelArena.radius * 2)
    #expect(minimumGap < 0.77)
  }

  @Test(arguments: [Float(0), 0.55])
  func earlyRetreatEscapesWhileALateStraightBackstepCanBeCaught(reaction: Float) throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    advance(&duel, seconds: reaction)
    advance(&duel, seconds: action.duration - reaction, command: .init(movement: action.direction))
    #expect(duel.hitsTaken == (reaction == 0 ? 0 : 1))
  }

  @Test func aSidestepMissLeavesTimeForAManuallyChosenCounter() throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    let side = SIMD2(-action.direction.y, action.direction.x)
    advance(&duel, seconds: 0.35)
    for _ in 0..<180 {
      if duel.enemy.action?.phase == .recovery { break }
      duel.step(.init(movement: side), deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.enemy.action?.phase == .recovery)
    #expect(duel.hitsTaken == 0 && duel.hitsLanded == 0)
    for _ in 0..<90 {
      if simd_distance(duel.hero.position, duel.enemy.position) <= 1.7 { break }
      duel.step(
        .init(movement: simd_normalize(duel.enemy.position - duel.hero.position)),
        deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.enemy.action?.phase == .recovery)
    #expect(duel.hitsLanded == 0, "a missed enemy attack never awards an automatic counter")
    duel.step(
      .init(
        movement: simd_normalize(duel.enemy.position - duel.hero.position), attackPressed: true),
      deltaTime: DuelSimulation.fixedStep)
    advance(&duel, seconds: 0.4)
    #expect(duel.hitsLanded == 1 && duel.hitsTaken == 0)
    #expect(duel.enemy.health == DuelSimulation.enemyMaxHealth - 24)
  }

  @Test func directionalGuardStillBlocksTheLungeAtItsExistingStaminaCost() throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    advance(&duel, seconds: action.duration, command: .init(guardHeld: true))
    #expect(duel.blocks == 1 && duel.hitsTaken == 0)
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth)
    #expect(duel.hero.stamina == DuelSimulation.maxStamina - action.profile.stamina)
  }

  @Test(arguments: [Float(0), 0.9])
  func aTimedForwardDodgeEvadesButAnEarlyDodgeStillHasAPunishableEnd(reaction: Float) throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    advance(&duel, seconds: reaction)
    duel.step(
      .init(movement: -action.direction, dodgePressed: true), deltaTime: DuelSimulation.fixedStep)
    advance(&duel, seconds: action.duration - reaction)
    #expect(duel.evasions == (reaction == 0 ? 0 : 1))
    #expect(duel.hitsTaken == (reaction == 0 ? 1 : 0))
  }

  @Test func interruptionKeepsTheSameLungeClockWithoutReplayingPastTravel() throws {
    var duel = try preparedThrust()
    let direction = try #require(duel.enemy.action?.direction)
    let side = SIMD2(-direction.y, direction.x)
    advance(&duel, seconds: 1.05, command: .init(movement: side))
    #expect(duel.enemy.action?.phase == .active)
    let uninterrupted = duel
    let action = duel.enemy.action
    let position = duel.enemy.position
    let elapsed = duel.elapsed
    for _ in 0..<3 { duel.interrupt() }
    #expect(
      duel.enemy.action == action && duel.enemy.position == position && duel.elapsed == elapsed)
    var control = uninterrupted
    advance(&duel, seconds: 1.3, command: .init(movement: side))
    advance(&control, seconds: 1.3, command: .init(movement: side))
    #expect(
      duel.enemy.position == control.enemy.position && duel.enemy.action == control.enemy.action)
    #expect(duel.hitsTaken == control.hitsTaken)
    duel.reset()
    #expect(duel.enemy.action == nil && duel.elapsed == 0 && duel.hitsTaken == 0)
  }

  @Test func aDiagonalCommittedStepStopsAtTheWallInsteadOfSlidingAlongIt() {
    let motion = PartyMotion(
      radius: DuelArena.radius,
      obstacles: [.init(minimum: [0.8, -5], maximum: [1.1, 5])])
    let start = SIMD2<Float>.zero
    let delta = SIMD2<Float>(2, -2)
    let stopped = motion.resolveStraight(start: start, delta: delta)
    #expect(abs(stopped.x + stopped.y) < 0.0001)
    #expect(stopped.x > 0.4 && stopped.x < 0.42)
    #expect(motion.canTraverse(from: start, to: stopped))
    #expect(simd_distance(motion.resolveStraight(start: stopped, delta: delta), stopped) < 0.0001)
  }

  @Test func theActualThrustStopsAtSceneryWithoutBendingItsCommittedPath() throws {
    var duel = try preparedThrust()
    let action = try #require(duel.enemy.action)
    let origin = duel.enemy.position
    let side = SIMD2(-action.direction.y, action.direction.x)
    advance(&duel, seconds: 0.55, command: .init(movement: side))
    // Change the ordinary collision context while both fighters are clear of the wall.
    // This isolates the committed movement from approach routing and occupied-body contact.
    let obstacles = [
      PartyMotion.Box(
        minimum: [origin.x + 0.9, origin.y - 5], maximum: [origin.x + 1.2, origin.y + 5])
    ]
    let motion = PartyMotion(radius: DuelArena.radius, obstacles: obstacles)
    #expect(motion.canTraverse(from: duel.hero.position, to: duel.hero.position))
    #expect(motion.canTraverse(from: origin, to: origin))
    duel.setObstacles(obstacles)
    while duel.enemy.action != nil {
      duel.step(.init(movement: side), deltaTime: DuelSimulation.fixedStep)
      #expect(abs(simd_dot(duel.enemy.position - origin, side)) < 0.0001)
      #expect(motion.canTraverse(from: origin, to: duel.enemy.position))
    }
    let travelled = simd_distance(origin, duel.enemy.position)
    #expect(travelled > 0.5 && travelled < 1)
    #expect(duel.hitsTaken == 0)
  }

  @Test func aCommittedStepFitsARealDoorGapButCannotCrossItsJamb() {
    let motion = PartyMotion(
      radius: DuelArena.radius,
      obstacles: [
        .init(minimum: [-3, 0], maximum: [-0.6, 0.3]),
        .init(minimum: [0.6, 0], maximum: [3, 0.3]),
      ])
    let clear = motion.resolveStraight(start: [0, 1.5], delta: [0, -3])
    let blocked = motion.resolveStraight(start: [0.5, 1.5], delta: [0, -3])
    #expect(simd_distance(clear, [0, -1.5]) < 0.0001)
    #expect(blocked.y > 0.3 && blocked.x == 0.5)
    #expect(abs(simd_distance(blocked, [0.6, 0.3]) - DuelArena.radius - PartyMotion.skin) < 0.0001)
    #expect(motion.canTraverse(from: [0.5, 1.5], to: blocked))
  }

  @Test(arguments: DungeonLayout.Level.allCases)
  func committedStepsRetainActualFloorAndStairHoleCollision(level: DungeonLayout.Level) {
    let motion = PartyMotion(
      radius: DuelArena.radius, obstacles: DungeonLayout.obstacles(shortcutOpen: true, level: level)
    )
    let start: SIMD2<Float>
    let delta: SIMD2<Float>
    switch level {
    case .ground: (start, delta) = ([0.8, 0.1], [0, -3])
    case .upper: (start, delta) = ([0.8, -4.55], [0, 3])
    case .cellar: (start, delta) = ([-15, -5.7], [0, 3])
    }
    #expect(motion.canTraverse(from: start, to: start))
    let stopped = motion.resolveStraight(start: start, delta: delta)
    #expect(motion.canTraverse(from: start, to: stopped))
    #expect(simd_distance(start, stopped) < 0.5)
    #expect(DungeonLayout.level(level).floors.contains { $0.contains(stopped) })
    #expect(!motion.canTraverse(from: start, to: start + delta))
  }

  private func preparedThrust() throws -> DuelSimulation {
    let home = -DuelArena.screenRight * 1.9
    var duel = DuelSimulation(
      heroPosition: .zero, enemyPosition: home, heroYaw: Movement.yaw(towards: home),
      obstacles: [], enemyHome: home, enemyLeash: 12, enemyEnabled: false)
    duel.beginEncounter(at: home, leash: 12, firstAttack: .thrust)
    for _ in 0..<300 {
      if duel.enemy.action != nil { break }
      duel.step(.neutral, deltaTime: DuelSimulation.fixedStep)
    }
    #expect(duel.enemy.action?.kind == .thrust && duel.enemy.action?.phase == .windup)
    _ = try #require(duel.enemy.action)
    return duel
  }

  private func advance(
    _ duel: inout DuelSimulation, seconds: Float, frameTime: Float = DuelSimulation.fixedStep,
    command: DuelCommand = .neutral
  ) {
    var remaining = seconds
    var input = command
    while remaining > 0.000001 {
      let dt = min(remaining, frameTime)
      duel.step(input, deltaTime: dt)
      remaining -= dt
      input.attackPressed = false
      input.dodgePressed = false
      input.focusPressed = false
    }
  }
}
