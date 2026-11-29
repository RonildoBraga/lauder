import Testing
import simd

@testable import Lauder

struct SentryReturnTests {
  @Test func anAlertedSentryPursuesAroundTheExteriorWallWithoutResettingOrClearing() throws {
    var run = DungeonRun()
    for target: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2], [0, 1.2], [5, 1.2], [5, -4]] {
      try walk(&run, to: target, sprint: true)
    }
    try #require(run.activeEncounter == 0)
    let health = try #require(run.enemy).health
    try wait(
      &run, seconds: 12, command: { _ in .neutral },
      until: {
        guard let enemy = $0.enemy else { return false }
        return enemy.position.x > 2.3 + DuelArena.radius && enemy.position.y < -0.6
      })
    #expect(run.activeEncounter == 0 && run.enemy?.health == health)
    #expect(run.clearedEncounters.isEmpty && run.outcome == .fighting)
    #expect(!run.objective.contains("blocked") && !run.healingUsed)
    #expect(!run.takeEvents().contains { if case .encounterCleared = $0 { true } else { false } })
    run.retry()
    #expect(run.enemies.isEmpty && run.hero.health == DuelSimulation.heroMaxHealth)
    run.restart()
    #expect(run.enemies.isEmpty && !run.shortcutOpen)
  }

  @Test func returnTrailRejectsMoreCornersAtItsBoundAndRetainsAClearWayHome() {
    // Alternating openings require real turns; no injected actor or obstacle overlap is used.
    let walls = (0..<70).map { index -> PartyMotion.Box in
      let x = Float(index * 4 + 2)
      return .init(
        minimum: [x, index.isMultiple(of: 2) ? -1 : 1],
        maximum: [x + 0.3, index.isMultiple(of: 2) ? 3 : 5])
    }
    let collision = PartyMotion(radius: DuelArena.radius, obstacles: walls)
    let home = SIMD2<Float>(0, 2)
    var trail = SentryReturnPath(home: home)
    var position = home
    var bounded = false
    for index in 0..<70 {
      let x = Float(index * 4 + 2)
      let y: Float = index.isMultiple(of: 2) ? 3.5 : 0.5
      for destination: SIMD2<Float> in [[x - 0.5, y], [x + 0.8, y]] {
        #expect(collision.canTraverse(from: position, to: destination))
        let retained = trail.points
        if !trail.record(from: position, to: destination, collision: collision) {
          #expect(trail.points == retained && trail.points.count == SentryReturnPath.capacity)
          bounded = true
          break
        }
        position = destination
      }
      if bounded { break }
    }
    #expect(bounded, "the fixture must reach the actual production path bound")
    for _ in 0..<SentryReturnPath.capacity where simd_distance(position, home) > 0.0001 {
      let target = trail.target(from: position, collision: collision)
      #expect(target != position && collision.canTraverse(from: position, to: target))
      let recorded = trail.record(from: position, to: target, collision: collision)
      #expect(recorded)
      position = target
    }
    #expect(position == home && trail.points == [home])
    #expect(SentryReturnPath(home: [4, 2]).points == [[4, 2]])
  }

  private func walk(_ run: inout DungeonRun, to target: SIMD2<Float>, sprint: Bool = false) throws {
    try wait(
      &run, seconds: 20,
      command: { .init(movement: simd_normalize(target - $0.hero.position), sprintHeld: sprint) },
      until: { simd_distance($0.hero.position, target) < 0.035 })
  }

  private func wait(
    _ run: inout DungeonRun, seconds: Float, command: (DungeonRun) -> DuelCommand,
    until done: (DungeonRun) -> Bool
  ) throws {
    let collision = PartyMotion(radius: DuelArena.radius, obstacles: run.obstacles)
    for _ in 0..<Int(seconds * 120) {
      if done(run) { return }
      let before = run.enemy?.position
      run.step(command(run), deltaTime: DuelSimulation.fixedStep)
      if let before, let after = run.enemy?.position {
        #expect(collision.canTraverse(from: before, to: after), "no return chord through scenery")
        #expect(simd_distance(before, after) <= 9 * DuelSimulation.fixedStep, "no visible teleport")
      }
      if run.outcome != .fighting { break }
    }
    try #require(
      done(run),
      "ordinary route stalled at \(run.hero.position), enemy \(String(describing: run.enemy?.position))"
    )
  }
}
