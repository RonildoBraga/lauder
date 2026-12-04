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

/// One combat clock and hero persist through the courtyard and authored house rooms.
struct DungeonRun: Sendable {
  private(set) var simulation: DuelSimulation
  var activeEncounter: Int? { simulation.primaryOpponentID }
  private(set) var clearedEncounters: Set<Int> = []
  private(set) var healingUsed = false
  private(set) var suppliesRecovered = false
  private(set) var shortcutOpen: Bool
  var currentLevel: DungeonLayout.Level { hero.location.level }
  private(set) var visitedLevels: Set<DungeonLayout.Level> = [.ground]
  private var alertedEncounters: Set<Int> = []
  private var events: [DungeonEvent] = []

  var hero: DuelFighter { simulation.hero }
  var enemy: DuelFighter? { activeEncounter == nil ? nil : simulation.enemy }
  var enemies: [DuelOpponent] { simulation.opponents }
  var outcome: DuelOutcome { simulation.outcome }
  var isFocused: Bool { simulation.isFocused }
  var isOnStairs: Bool { hero.location.stair != nil }
  var heroInsideBuilding: Bool { simulation.heroInsideBuilding }
  var heroElevation: Float { hero.location.elevation(at: hero.position) }
  var enemyElevation: Float { enemy.map { $0.location.elevation(at: $0.position) } ?? 0 }
  var visibilityLevel: DungeonLayout.Level {
    guard let activeStair = hero.location.stair else { return currentLevel }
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
    hero.location.stair.map { DungeonLayout.stairs[$0].collision }
      ?? DungeonLayout.obstacles(shortcutOpen: shortcutOpen, level: currentLevel)
  }

  /// Presentation follows each actor's actual floor/ramp; another storey never reveals a guard.
  var visibleEnemies: [DuelOpponent] {
    var result = enemies.filter { opponent in
      guard simulation.canEngage(opponent.fighter) else { return false }
      let location = opponent.fighter.location
      if let id = location.stair {
        let stair = DungeonLayout.stairs[id]
        return stair.from == visibilityLevel || stair.to == visibilityLevel
      }
      return hero.location.connectedLevels.contains(location.level)
    }
    if !isOnStairs && outcome == .fighting {
      for encounter in DungeonLayout.encounters
      where !alertedEncounters.contains(encounter.id) && encounter.level == currentLevel
        && simd_distance(hero.position, encounter.home) <= 7
        && simulation.hasClearPath(to: encounter.home)
      {
        let fighter = DuelFighter(
          position: encounter.home, location: DuelLocation(level: encounter.level),
          yaw: Movement.yaw(towards: hero.position - encounter.home),
          health: DuelSimulation.enemyMaxHealth)
        if simulation.canEngage(fighter) {
          result.append(DuelOpponent(id: encounter.id, fighter: fighter))
        }
      }
    }
    return result.sorted { $0.id < $1.id }
  }

  var visibleEnemy: DuelFighter? {
    visibleEnemies.first(where: { $0.id == activeEncounter })?.fighter
      ?? visibleEnemies.min(by: {
        simd_distance_squared(hero.position, $0.fighter.position)
          < simd_distance_squared(hero.position, $1.fighter.position)
      })?.fighter
  }

  var objective: String {
    if outcome == .lost { return "Return to the courtyard and try again." }
    if outcome == .won { return "Supplies delivered safely outside." }
    if isOnStairs { return "Follow the stairs; reverse direction to turn back." }
    if enemies.count > 1 { return "Multiple pursuers. Keep room to retreat." }
    if !enemies.isEmpty { return "Enemy pursuing. Keep an escape route." }
    if suppliesRecovered {
      if !healingUsed && hero.health < DuelSimulation.heroMaxHealth {
        return "Supplies secured; medicine in the hall or southwest exit."
      }
      return "Supplies secured → southwest exit."
    }
    if shortcutOpen {
      return "Rear door open → supplies in the rear room."
    }
    if clearedEncounters.contains(0) {
      return !healingUsed && hero.health < DuelSimulation.heroMaxHealth
        ? "Medicine in the hall; supplies in the rear room."
        : "Rear-room supplies; hall control opens rear door."
    }
    return "Recover rear-room supplies; enter from the east."
  }

  init() { self.init(shortcutOpen: false) }

  private init(shortcutOpen: Bool) {
    self.shortcutOpen = shortcutOpen
    simulation = DuelSimulation(
      heroPosition: DungeonLayout.heroSpawn,
      obstacles: DungeonLayout.obstacles(shortcutOpen: shortcutOpen),
      enemyEnabled: false, endsOnEnemyDefeat: false)
    simulation.useHouse(shortcutOpen: shortcutOpen)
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
    simulation.step(command, deltaTime: deltaTime)
    collectCombatEvents()
    visitedLevels.insert(currentLevel)
    guard outcome == .fighting else { return }
    let alive = Set(enemies.map(\.id))
    for id in alertedEncounters.subtracting(alive).subtracting(clearedEncounters).sorted() {
      clearedEncounters.insert(id)
      emit(.encounterCleared(id))
    }
    for next in DungeonLayout.encounters
    where !alertedEncounters.contains(next.id) && !isOnStairs && next.level == currentLevel
      && next.activation.contains(hero.position)
    {
      simulation.beginEncounter(
        at: next.home, leash: next.leash, firstAttack: next.firstAttack,
        id: next.id, level: next.level)
      alertedEncounters.insert(next.id)
      emit(.encounterStarted(next.id))
    }
    if currentLevel == .ground,
      simd_distance(hero.position, DungeonLayout.shortcutControl) < 0.8
    {
      openShortcut()
    }
    if !isOnStairs, currentLevel == DungeonLayout.healingLevel,
      DungeonLayout.healingArea.contains(hero.position)
    {
      if !healingUsed {
        let recovered = simulation.heal(40)
        if recovered > 0 {
          healingUsed = true
          emit(.healed(recovered))
        }
      }
    }
    if !suppliesRecovered, !isOnStairs, currentLevel == DungeonLayout.suppliesLevel,
      DungeonLayout.suppliesArea.contains(hero.position)
    {
      suppliesRecovered = true
      emit(.suppliesRecovered)
    }
    if currentLevel == .ground, DungeonLayout.shortcutOpening.contains(hero.position) {
      openShortcut()
    }
    if suppliesRecovered, !isOnStairs, currentLevel == DungeonLayout.exitLevel,
      DungeonLayout.exitArea.contains(hero.position)
    {
      simulation.complete()
      collectCombatEvents()
    }
  }

  private mutating func openShortcut() {
    guard !shortcutOpen else { return }
    shortcutOpen = true
    simulation.useHouse(shortcutOpen: true)
    emit(.shortcutOpened)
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
