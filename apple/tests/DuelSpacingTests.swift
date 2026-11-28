import Testing
import simd

@testable import Lauder

struct DuelSpacingTests {
  // Retain the reported corner regression independently of the active house floor plan.
  private var cornerObstacles: [PartyMotion.Box] {
    [
      .init(minimum: [-6.3, -5.3], maximum: [-6, 2.3]),
      .init(minimum: [2, -5.3], maximum: [2.3, 2.3]),
      .init(minimum: [-6, -5.3], maximum: [2, -5]),
      .init(minimum: [-6, 2], maximum: [2, 2.3]),
    ]
  }

  @Test(arguments: [false, true])
  func focusedCornersUseAShorterClearSlotBeforeCommitting(oppositeCorner: Bool) throws {
    let hero: SIMD2<Float> = oppositeCorner ? [-5.05, -4.05] : [0.82, 0.94]
    let enemy: SIMD2<Float> = oppositeCorner ? [-3.9, -2.6] : [-0.27, -0.52]
    let motion = PartyMotion(
      radius: DuelArena.radius, obstacles: cornerObstacles)
    let fullSlot = DuelArena.screenRight * 1.9 * 0.8
    #expect(!motion.canTraverse(from: hero, to: hero + fullSlot))
    #expect(!motion.canTraverse(from: hero, to: hero - fullSlot))
    var duel = cornerDuel(hero: hero, enemy: enemy)
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    while duel.enemy.action == nil, duel.elapsed < 1.35 {
      duel.step(.init(guardHeld: true), deltaTime: DuelSimulation.fixedStep)
      #expect(motion.canTraverse(from: duel.enemy.position, to: duel.enemy.position))
      #expect(simd_distance(duel.hero.position, duel.enemy.position) >= DuelArena.radius * 2)
    }
    _ = try #require(duel.enemy.action, "the shorter slot must not postpone an attack forever")
    #expect(abs(simd_dot(duel.enemy.position - hero, DuelArena.screenRight)) > 0.8)
    #expect(!overlapsOnScreen(duel), "a blocked full slot must not force a depth-aligned attack")
  }

  @Test(arguments: [30, 55, 60, 70, 120])
  func focusedCornerCountersStayReadableAcrossFrameSchedules(frameRate: Int) {
    // This reproduces the close-to-wall position from the independently recorded Focus run.
    // Ordinary guard/counter/retreat commands must still win; no injected damage or progress.
    var duel = cornerDuel(hero: [0.814, 0.937], enemy: [-0.269, -0.521])
    let dt = 1 / Float(frameRate)
    duel.step(.init(focusPressed: true), deltaTime: dt)
    var retreating = false
    var overlapFrames = 0
    var engagedFrames = 0
    for frame in 0..<(45 * frameRate) {
      if duel.outcome != .fighting { break }
      let command = counterCommand(duel, frame: frame, retreating: &retreating)
      duel.step(command, deltaTime: dt)
      if duel.outcome == .fighting {
        engagedFrames += 1
        if overlapsOnScreen(duel) { overlapFrames += 1 }
      }
    }
    #expect(duel.outcome == .won && duel.hitsLanded == 7)
    #expect(duel.blocks > 0 && duel.hero.health == DuelSimulation.heroMaxHealth)
    #expect(engagedFrames > frameRate * 10, "measure the fight, not only its readable ending")
    #expect(Float(overlapFrames) / Float(max(1, engagedFrames)) < 0.1)
  }

  @Test func focusedCornerPursuitStillReleasesAtTheLeashAndReturnsHome() {
    var duel = DuelSimulation(
      heroPosition: [0, 1.4], enemyPosition: .zero, obstacles: [], enemyHome: .zero)
    duel.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    for _ in 0..<360 {
      duel.step(.init(movement: [1, 0]), deltaTime: DuelSimulation.fixedStep)
    }
    #expect(!duel.isFocused && simd_distance(duel.hero.position, .zero) > 5.5)
    for _ in 0..<360 { duel.step(.neutral, deltaTime: DuelSimulation.fixedStep) }
    #expect(duel.enemy.action == nil)
    #expect(simd_distance(duel.enemy.position, .zero) < 0.11)
    #expect(duel.hero.health == DuelSimulation.heroMaxHealth)
  }

  private func cornerDuel(hero: SIMD2<Float>, enemy: SIMD2<Float>) -> DuelSimulation {
    DuelSimulation(
      heroPosition: hero, enemyPosition: enemy,
      obstacles: cornerObstacles,
      enemyHome: DungeonLayout.encounters[0].home)
  }

  private func counterCommand(
    _ duel: DuelSimulation, frame: Int, retreating: inout Bool
  ) -> DuelCommand {
    if !duel.isFocused { return .init(focusPressed: frame.isMultiple(of: 2)) }
    let offset = duel.enemy.position - duel.hero.position
    let distance = simd_length(offset)
    if duel.hero.stamina < 35 { retreating = true }
    if duel.hero.stamina >= 80 { retreating = false }
    if retreating, duel.enemy.action?.phase != .active {
      return simd_distance(duel.hero.position, DungeonLayout.encounters[0].home) < 4
        ? .init(movement: -simd_normalize(offset)) : .neutral
    }
    if let action = duel.enemy.action {
      if action.phase == .active || (action.phase == .windup && action.phaseProgress > 0.55) {
        return .init(guardHeld: true)
      }
      if action.phase == .recovery, action.duration - action.elapsed > 0.4,
        duel.hero.action == nil, distance <= 2.1
      {
        return .init(attackPressed: frame.isMultiple(of: 2))
      }
    }
    return distance > 1.8 ? .init(movement: simd_normalize(offset)) : .neutral
  }

  private func overlapsOnScreen(_ duel: DuelSimulation) -> Bool {
    // The fixed orthographic 35°/45° view: horizontal ground separation under 0.35m and
    // projected vertical separation below the projected height of a 1.85m figure. This
    // relative measure is independent of camera damping or focused midpoint composition.
    let offset = duel.enemy.position - duel.hero.position
    let depth = simd_dot(offset, simd_normalize(SIMD2<Float>(1, 1)))
    return abs(simd_dot(offset, DuelArena.screenRight)) < 0.35
      && abs(depth) * sin(35 * .pi / 180) < 1.85 * cos(35 * .pi / 180)
  }
}
