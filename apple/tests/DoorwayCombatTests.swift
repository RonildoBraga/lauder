import Testing
import simd

@testable import Lauder

struct DoorwayCombatTests {
  // Issue #323 sampled 720 fixed steps as 12 seconds. At 120 Hz that covers only six
  // seconds, mostly spent approaching the door. Keep every reported position and use
  // the simulation clock so a doorway stall is distinguished from ordinary pursuit.
  private static let doorwayPositions: [SIMD2<Float>] = [
    [2.39, 1.95], [2.39, 2.15], [2.39, 2.35],
    [2.42, 1.95], [2.42, 2.15], [2.42, 2.35],
    [2.46, 1.75], [2.46, 1.95], [2.46, 2.15], [2.46, 2.35],
    [2.50, 1.75], [2.50, 1.95], [2.50, 2.15], [2.50, 2.35],
    [2.58, 1.55], [2.58, 1.75], [2.58, 1.95], [2.58, 2.15], [2.58, 2.35],
    [2.65, 1.35], [2.65, 1.55], [2.65, 1.75], [2.65, 1.95], [2.65, 2.15], [2.65, 2.35],
    [-18.73, -4.6], [-18.73, -4.4], [-18.80, -4.6], [-18.80, -4.4],
  ]

  @Test(arguments: doorwayPositions, [Float(1) / 120, Float(1) / 30])
  func guardsReachAndHitStationaryTargetsAtBothExteriorDoors(
    hero: SIMD2<Float>, frameTime: Float
  ) throws {
    let east = hero.x > 0
    let door: SIMD2<Float> = east ? [2, 0.75] : [-18.15, -3]
    let start: SIMD2<Float> = east ? [-4, -4] : [-12.75, -3]
    let space = DuelSpace.house(shortcutOpen: true)
    let motion = space.collision(at: .init())
    // Historical probes were beside edge-touching walls. Filled corners occupy some of
    // those points now; approach through real collision instead of spawning inside stone.
    let outside = SIMD2<Float>(east ? 3.2 : -19.2, hero.y)
    try #require(motion.canTraverse(from: outside, to: outside))
    let target = motion.resolve(start: outside, delta: hero - outside)
    try #require(motion.canTraverse(from: target, to: target))
    let evidence = "reported \(hero), resolved \(target), step \(frameTime)"
    #expect(simd_distance(hero, target) <= DuelArena.radius + PartyMotion.skin, "\(evidence)")
    if motion.canTraverse(from: hero, to: hero) {
      #expect(
        simd_distance(hero, target) < 0.0001, "A valid target must remain unchanged: \(evidence)")
    }
    #expect(!DungeonLayout.interiorContains(target, level: .ground))
    var duel = DuelSimulation(
      heroPosition: target, heroYaw: Movement.yaw(towards: door - target),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: true)
    duel.beginEncounter(at: start, leash: 5.5, firstAttack: .sweep, id: 7)
    var firstHit: Float?
    var windupObserved = false
    while duel.elapsed < 12, duel.outcome == .fighting {
      duel.step(.neutral, deltaTime: frameTime)
      if duel.enemy.action?.phase == .windup { windupObserved = true }
      if firstHit == nil, duel.hitsTaken > 0 {
        firstHit = duel.elapsed
        let touching =
          simd_distance(duel.enemy.position, duel.hero.position)
          <= 2 * DuelArena.radius + PartyMotion.skin + 0.0001
        // Contact may use a clear thin segment between touching bodies; it need not
        // provide clearance to move another whole body around the rounded corner.
        #expect(duel.canEngage(duel.enemy))
        #expect(motion.hasClearSegment(from: duel.enemy.position, to: duel.hero.position))
        #expect(space.canContact(from: duel.enemy, to: duel.hero) || touching)
      }
      #expect(simd_distance(duel.hero.position, duel.enemy.position) >= DuelArena.radius * 2)
    }
    #expect(windupObserved, "\(evidence): the approach must preserve the attack telegraph")
    #expect(
      firstHit != nil,
      "\(evidence): a stationary target beside an open doorway must not stay invulnerable")
    #expect(
      duel.hero.position == target, "pursuit must not move the stationary hero through scenery")
  }

  @Test(arguments: [Float(1) / 120, Float(1) / 30])
  func aSolidWallStillPreventsHitsAtOtherwiseValidWeaponRange(frameTime: Float) {
    let wall = PartyMotion.Box(minimum: [0.55, -10], maximum: [0.85, 10])
    var duel = DuelSimulation(
      heroPosition: [1.4, 0], enemyPosition: .zero, obstacles: [wall], enemyHome: .zero)
    let space = DuelSpace.flat([wall])
    #expect(simd_distance(duel.hero.position, duel.enemy.position) < 1.9)
    #expect(!space.canContact(from: duel.enemy, to: duel.hero))
    while duel.elapsed < 12, duel.outcome == .fighting {
      duel.step(.neutral, deltaTime: frameTime)
      #expect(!space.canContact(from: duel.enemy, to: duel.hero))
    }
    #expect(duel.hitsTaken == 0 && duel.hero.health == DuelSimulation.heroMaxHealth)
    #expect(duel.opponentAttackCounts.isEmpty)
  }
}
