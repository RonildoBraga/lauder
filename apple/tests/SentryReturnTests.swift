import Testing
import simd

@testable import Lauder

struct SentryReturnTests {
  @Test func anOutsideSentryReturnsThroughTheDoorBeforeDisengaging() throws {
    var run = DungeonRun()
    for target: SIMD2<Float> in [[3.2, 5.2], [3.2, 1.2], [0, 1.2], [2.7, 0.75]] {
      try walk(&run, to: target)
    }
    try #require(run.activeEncounter == 0)
    run.step(.init(focusPressed: true), deltaTime: DuelSimulation.fixedStep)
    try wait(
      &run, seconds: 8, command: { _ in .init(guardHeld: true) },
      until: { $0.enemy?.action?.kind == .thrust && $0.enemy?.action?.phase == .windup })
    let accepted = try #require(run.enemy?.action)
    let beforeLunge = try #require(run.enemy).position
    try walk(&run, to: [3.8, 0.75])
    try walk(&run, to: [3.8, -0.6])
    #expect(run.enemy?.action?.direction == accepted.direction)
    try walk(&run, to: [2.8, -3.5], sprint: true)
    #expect(run.enemy?.action?.phase == .recovery, "leashing must not cancel an owed lunge")
    #expect(simd_distance(try #require(run.enemy).position, beforeLunge) > 1.8)
    try wait(
      &run, seconds: 6,
      command: { .init(guardHeld: true, focusPressed: !$0.isFocused) },
      until: { ($0.enemy?.position.y ?? 0) < -0.6 })
    let outside = try #require(run.enemy).position
    let collision = PartyMotion(radius: DuelArena.radius, obstacles: run.obstacles)
    #expect(!collision.canTraverse(from: outside, to: DungeonLayout.encounters[0].home))
    try walk(&run, to: [3.8, -0.6])
    try walk(&run, to: [8, -3], sprint: true)
    let health = run.hero.health
    let cleared = run.clearedEncounters
    _ = run.takeEvents()
    try wait(
      &run, seconds: 12, command: { _ in .neutral }, until: { $0.activeEncounter == nil })
    #expect(run.hero.health == health && health > 0)
    #expect(run.clearedEncounters == cleared && cleared.isEmpty && run.outcome == .fighting)
    #expect(!run.isFocused && !run.simulation.enemyEnabled && run.simulation.enemy.action == nil)
    #expect(simd_distance(run.simulation.enemy.position, DungeonLayout.encounters[0].home) < 0.15)
    #expect(!run.objective.contains("blocked"))
    #expect(!run.takeEvents().contains { if case .encounterCleared = $0 { true } else { false } })

    for target: SIMD2<Float> in [[3.8, -0.6], [3.8, 0.75], [0, 1.2]] {
      try walk(&run, to: target)
    }
    #expect(run.activeEncounter == 0 && run.enemy?.health == DuelSimulation.enemyMaxHealth)
    #expect(run.hero.health == health && run.clearedEncounters.isEmpty)
    run.retry()
    #expect(run.activeEncounter == nil && run.hero.health == DuelSimulation.heroMaxHealth)
    run.restart()
    #expect(run.activeEncounter == nil && !run.shortcutOpen)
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
