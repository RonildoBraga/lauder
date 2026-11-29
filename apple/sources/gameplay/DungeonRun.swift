import simd

enum DungeonEvent: Equatable, Sendable {
  case combat(DuelEvent)
  case encounterStarted(Int)
  case encounterCleared(Int)
  case healed(Float)
  case suppliesRecovered
  case shortcutOpened
  case finished(DuelOutcome)
}

/// One combat clock and hero persist through the courtyard, storeys and authored stair ramps.
struct DungeonRun: Sendable {
  private(set) var simulation: DuelSimulation
  private(set) var activeEncounter: Int?
  private(set) var clearedEncounters: Set<Int> = []
  private(set) var healingUsed = false
  private(set) var suppliesRecovered = false
  private(set) var shortcutOpen: Bool
  private(set) var currentLevel: DungeonLayout.Level = .ground
  private(set) var visitedLevels: Set<DungeonLayout.Level> = [.ground]
  private var activeStair: Int?
  private var events: [DungeonEvent] = []

  var hero: DuelFighter { simulation.hero }
  var enemy: DuelFighter? { activeEncounter == nil ? nil : simulation.enemy }
  var outcome: DuelOutcome { simulation.outcome }
  var isFocused: Bool { simulation.isFocused }
  var isOnStairs: Bool { activeStair != nil }
  var heroElevation: Float {
    activeStair.map { DungeonLayout.stairs[$0].elevation(at: hero.position) }
      ?? DungeonLayout.level(currentLevel).elevation
  }
  var enemyElevation: Float {
    activeEncounter.flatMap { id in DungeonLayout.encounters.first { $0.id == id } }
      .map { DungeonLayout.level($0.level).elevation } ?? 0
  }
  var visibilityLevel: DungeonLayout.Level {
    guard let activeStair else { return currentLevel }
    let stair = DungeonLayout.stairs[activeStair]
    let ascending =
      DungeonLayout.level(stair.from).elevation < DungeonLayout.level(stair.to).elevation
    let lower = ascending ? stair.from : stair.to
    let higher = ascending ? stair.to : stair.from
    // Keep the upper landing visible while the feet are already on it. Its authored hole
    // exposes the ramp; hiding that slab until collision handover would make the hero float.
    return heroElevation >= DungeonLayout.level(higher).elevation - 0.01 ? higher : lower
  }
  var obstacles: [PartyMotion.Box] {
    activeStair.map { DungeonLayout.stairs[$0].collision }
      ?? DungeonLayout.obstacles(shortcutOpen: shortcutOpen, level: currentLevel)
  }

  /// A guard is never previewed through a floor, a closed wall, or during a stair transition.
  var visibleEnemy: DuelFighter? {
    if let enemy { return enemy }
    guard !isOnStairs, outcome == .fighting,
      let next = DungeonLayout.encounters.filter({
        !clearedEncounters.contains($0.id) && $0.level == currentLevel
          && simd_distance(hero.position, $0.home) <= 7 && simulation.hasClearPath(to: $0.home)
      }).min(by: {
        simd_distance_squared(hero.position, $0.home)
          < simd_distance_squared(hero.position, $1.home)
      })
    else { return nil }
    return DuelFighter(
      position: next.home, yaw: Movement.yaw(towards: hero.position - next.home),
      health: DuelSimulation.enemyMaxHealth)
  }

  var objective: String {
    if outcome == .lost { return "Return to the courtyard and try again." }
    if outcome == .won { return "Supplies delivered safely outside." }
    if isOnStairs { return "Follow the stairs; reverse direction to turn back." }
    if let activeEncounter {
      return activeEncounter == 0
        ? "Workshop sentry: fight or retreat."
        : "Living-room sentry: fight or retreat."
    }
    if suppliesRecovered {
      return "Supplies secured → southwest exit."
    }
    if shortcutOpen {
      return "Rear door open → cellar supplies."
    }
    if clearedEncounters.contains(0) {
      return "Cellar supplies; upstairs opens rear door."
    }
    return "Recover cellar supplies; enter from the east."
  }

  init() { self.init(shortcutOpen: false) }

  private init(shortcutOpen: Bool) {
    self.shortcutOpen = shortcutOpen
    simulation = DuelSimulation(
      heroPosition: DungeonLayout.heroSpawn,
      obstacles: DungeonLayout.obstacles(shortcutOpen: shortcutOpen),
      enemyEnabled: false, endsOnEnemyDefeat: false)
  }

  /// Death resets encounters and finds; only the unlocked service shortcut persists.
  mutating func retry() { self = DungeonRun(shortcutOpen: shortcutOpen) }
  mutating func restart() { self = DungeonRun() }

  mutating func interrupt() {
    simulation.interrupt()
    events.removeAll(keepingCapacity: true)
  }

  mutating func takeEvents() -> [DungeonEvent] {
    let result = events
    events.removeAll(keepingCapacity: true)
    return result
  }

  mutating func step(_ command: DuelCommand, deltaTime: Float) {
    guard outcome == .fighting, deltaTime.isFinite, deltaTime > 0 else { return }
    var remaining = min(deltaTime, 0.25)
    var input = command
    while remaining > 0.000001, outcome == .fighting {
      let dt = min(remaining, DuelSimulation.fixedStep)
      tick(input, deltaTime: dt)
      input.attackPressed = false
      input.dodgePressed = false
      input.focusPressed = false
      remaining -= dt
    }
  }

  private mutating func tick(_ command: DuelCommand, deltaTime: Float) {
    var input = command
    if activeStair == nil, activeEncounter == nil, hero.action == nil,
      !command.attackPressed, !command.dodgePressed, !command.guardHeld,
      let stair = DungeonLayout.stairs.first(where: {
        $0.entry(from: currentLevel, at: hero.position, movement: command.movement)
      })
    {
      activeStair = stair.id
      // Changing to stair traversal consumes future combat intent as well as raw buttons.
      // The previous action has finished, but its late-recovery buffer may still be live.
      simulation.interrupt()
      simulation.setObstacles(stair.collision)
    }
    if let activeStair {
      let stair = DungeonLayout.stairs[activeStair]
      // Stair traversal is a bounded ramp: no free falling, sideways steps off its edge,
      // attacks across levels or extra root-motion owner. The ordinary clock still advances.
      let rise = DungeonLayout.level(stair.to).elevation - DungeonLayout.level(stair.from).elevation
      let slopeScale = stair.length / sqrt(stair.length * stair.length + rise * rise)
      input.movement = stair.direction * simd_dot(command.movement, stair.direction) * slopeScale
      input.attackPressed = false
      input.dodgePressed = false
      input.guardHeld = false
      input.focusPressed = false
      input.sprintHeld = false
    }
    simulation.step(input, deltaTime: deltaTime)
    collectCombatEvents()
    updateStairExit(movement: command.movement)
    guard outcome == .fighting, !isOnStairs else { return }
    if let id = activeEncounter, simulation.enemy.health == 0 {
      clearedEncounters.insert(id)
      activeEncounter = nil
      emit(.encounterCleared(id))
    }
    if let id = activeEncounter,
      let encounter = DungeonLayout.encounters.first(where: { $0.id == id }),
      simd_distance(hero.position, encounter.home) > encounter.leash + 0.75,
      simd_distance(simulation.enemy.position, encounter.home) < 0.15,
      simulation.enemy.action == nil
    {
      // Retreat is real: no clear credit or banked chip damage. Existing recovery is owed
      // before disengagement; re-entry creates a full-health sentry without healing the hero.
      simulation.endEncounter()
      activeEncounter = nil
    }
    if activeEncounter == nil,
      let next = DungeonLayout.encounters.first(where: {
        !clearedEncounters.contains($0.id) && $0.level == currentLevel
          && $0.activation.contains(hero.position)
      })
    {
      simulation.beginEncounter(at: next.home, leash: next.leash, firstAttack: next.firstAttack)
      activeEncounter = next.id
      emit(.encounterStarted(next.id))
    }
    if currentLevel == .upper,
      simd_distance(hero.position, DungeonLayout.upperDiscovery) < 0.8
    {
      openShortcut()
    }
    if currentLevel == DungeonLayout.healingLevel, activeEncounter == nil,
      DungeonLayout.healingArea.contains(hero.position)
    {
      if !healingUsed {
        let recovered = simulation.heal(40)
        if recovered > 0 {
          healingUsed = true
          emit(.healed(recovered))
        }
      }
      if !suppliesRecovered {
        suppliesRecovered = true
        emit(.suppliesRecovered)
      }
    }
    if currentLevel == .ground, DungeonLayout.shortcutOpening.contains(hero.position) {
      openShortcut()
    }
    if suppliesRecovered, currentLevel == DungeonLayout.exitLevel,
      DungeonLayout.exitArea.contains(hero.position)
    {
      simulation.complete()
      collectCombatEvents()
    }
  }

  private mutating func openShortcut() {
    guard !shortcutOpen else { return }
    shortcutOpen = true
    simulation.setObstacles(DungeonLayout.obstacles(shortcutOpen: true, level: currentLevel))
    emit(.shortcutOpened)
  }

  private mutating func updateStairExit(movement: SIMD2<Float>) {
    guard let activeStair else { return }
    let stair = DungeonLayout.stairs[activeStair]
    let progress = stair.progress(at: hero.position)
    let axialInput = simd_dot(movement, stair.direction)
    let arrived: DungeonLayout.Level?
    let clearance = (DuelArena.radius + PartyMotion.skin + 0.01) / stair.length
    if progress <= -clearance, axialInput < 0 {
      arrived = stair.from
    } else if progress >= 1 + clearance, axialInput > 0 {
      arrived = stair.to
    } else {
      arrived = nil
    }
    guard let arrived else { return }
    self.activeStair = nil
    currentLevel = arrived
    visitedLevels.insert(arrived)
    simulation.setObstacles(DungeonLayout.obstacles(shortcutOpen: shortcutOpen, level: arrived))
  }

  private mutating func collectCombatEvents() {
    for event in simulation.takeEvents() {
      if case .finished(let result) = event {
        emit(.finished(result))
      } else {
        emit(.combat(event))
      }
    }
  }

  private mutating func emit(_ event: DungeonEvent) {
    if events.count == 32 { events.removeFirst() }
    events.append(event)
  }
}
