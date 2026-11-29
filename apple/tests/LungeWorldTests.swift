import Testing
import simd

@testable import Lauder

@MainActor
struct LungeWorldTests {
  @Test func pauseDuringTravelPreservesTheSameLungeWithoutAResumeBurst() throws {
    let world = try movingLungeWorld()
    let action = try #require(world.run.enemy?.action)
    let position = world.simulation.enemy.position
    let time = world.simulation.elapsed
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    for _ in 0..<30 {
      world.update(
        raw: .init(controllerAttack: true, controllerDodge: true, right: true), deltaTime: 1 / 30)
    }
    #expect(world.isPaused && world.simulation.elapsed == time)
    #expect(world.simulation.enemy.position == position && world.run.enemy?.action == action)
    world.update(raw: .init(), deltaTime: 1 / 60)
    world.update(raw: .init(keyboardPause: true), deltaTime: 1 / 60)
    world.update(raw: .init(controllerAttack: true, right: true), deltaTime: 1 / 60)
    #expect(!world.isPaused && world.controls.needsNeutralInput)
    #expect(world.simulation.elapsed == time && world.simulation.enemy.position == position)
    world.update(raw: .init(), deltaTime: 1 / 60)
    let resumed = try #require(world.run.enemy?.action)
    #expect(resumed.kind == .thrust && resumed.direction == action.direction)
    #expect(resumed.elapsed > action.elapsed && resumed.elapsed - action.elapsed < 0.018)
    #expect(
      simd_distance(position, world.simulation.enemy.position)
        <= action.lungeDistance / action.profile.active / 60 + 0.001)
    #expect(world.run.hero.action == nil, "paused attacks cannot replay on Resume")
  }

  @Test(arguments: [false, true])
  func anInputReleaseGateFreezesTravelAndResetClearsTheCommittedAttack(wholeRun: Bool) throws {
    let world = try movingLungeWorld()
    let position = world.simulation.enemy.position
    let action = world.run.enemy?.action
    let time = world.simulation.elapsed
    world.controls.requireNeutralInput()
    for _ in 0..<20 {
      world.update(raw: .init(controllerAttack: true, right: true), deltaTime: 1 / 30)
    }
    #expect(world.controls.needsNeutralInput && world.simulation.elapsed == time)
    #expect(world.run.enemy?.action == action && world.simulation.enemy.position == position)
    if wholeRun { world.restart() } else { world.retry() }
    #expect(world.run.activeEncounter == nil && world.simulation.enemy.action == nil)
    #expect(world.run.hero.position == DungeonLayout.heroSpawn)
    #expect(world.controls.needsNeutralInput && world.simulation.elapsed == 0)
    world.update(raw: .init(), deltaTime: 1 / 60)
    #expect(world.simulation.enemy.action == nil && world.run.hero.action == nil)
    #expect(world.run.hero.position == DungeonLayout.heroSpawn)
  }

  private func movingLungeWorld() throws -> GameWorld {
    let world = firstEncounterWorld()
    world.update(raw: .init(controllerFocus: true), deltaTime: 1 / 60)
    var frames = 0
    while !(world.run.enemy?.action.map {
      $0.kind == .thrust && $0.phase == .active && $0.phaseProgress >= 0.15
    } ?? false) {
      try #require(frames < 1200, "The real first encounter never reached its moving thrust")
      world.update(raw: .init(controllerGuard: true), deltaTime: 1 / 60)
      frames += 1
    }
    #expect(world.simulation.blocks > 0 && world.run.hero.health == 100)
    return world
  }
}
