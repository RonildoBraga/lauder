import simd

enum DuelSide: Equatable, Sendable { case hero, enemy }
enum DuelOutcome: Equatable, Sendable { case fighting, won, lost }

struct DuelCommand: Equatable, Sendable {
  var movement: SIMD2<Float> = .zero
  var attackPressed = false
  var guardHeld = false
  var sprintHeld = false
  var dodgePressed = false
  var focusPressed = false

  static let neutral = DuelCommand()
}

enum DuelEvent: Equatable, Sendable {
  case swung(DuelSide)
  #if DEBUG
    case actionStarted(DuelSide, DuelAction.Kind)
  #endif
  case hit(DuelSide)
  case blocked, evaded, guardBroken
  case finished(DuelOutcome)
}

/// One clock controls both contact and the pose presented by the scene.
struct DuelAction: Equatable, Sendable {
  enum Kind: Equatable, Sendable { case slash, sweep, thrust, dodge }
  enum Phase: Equatable, Sendable { case windup, active, recovery }

  struct Profile: Equatable, Sendable {
    let windup: Float
    let active: Float
    let recovery: Float
    let reach: Float
    let halfAngle: Float
    let damage: Float
    let stamina: Float
  }

  let kind: Kind
  let direction: SIMD2<Float>
  var elapsed: Float = 0
  var previousElapsed: Float = 0
  var contacted = false

  var profile: Profile {
    switch kind {
    case .slash:
      Profile(
        windup: 0.19, active: 0.16, recovery: 0.32, reach: 1.8,
        halfAngle: .pi / 3, damage: 24, stamina: 24)
    case .sweep:
      Profile(
        windup: 0.65, active: 0.22, recovery: 0.9, reach: 2.05,
        halfAngle: .pi * 0.58, damage: 40, stamina: 22)
    case .thrust:
      Profile(
        windup: 0.95, active: 0.24, recovery: 1.1, reach: 2.75,
        halfAngle: .pi / 9, damage: 65, stamina: 34)
    case .dodge:
      Profile(
        windup: 0.03, active: 0.2, recovery: 0.24, reach: 0,
        halfAngle: 0, damage: 0, stamina: 30)
    }
  }

  var duration: Float { profile.windup + profile.active + profile.recovery }
  var phase: Phase {
    if elapsed < profile.windup { return .windup }
    return elapsed < profile.windup + profile.active ? .active : .recovery
  }
  var progress: Float { min(1, elapsed / duration) }
  var phaseProgress: Float {
    let p = profile
    switch phase {
    case .windup: return min(1, elapsed / p.windup)
    case .active: return min(1, (elapsed - p.windup) / p.active)
    case .recovery: return min(1, (elapsed - p.windup - p.active) / p.recovery)
    }
  }
  var isInvulnerable: Bool { kind == .dodge && phase == .active }

  /// Only the committed thrust translates its fighter, during its active interval.
  var lungeDistance: Float { kind == .thrust ? 2 : 0 }

  func lungeTravel(at time: Float) -> Float {
    lungeDistance * min(1, max(0, (time - profile.windup) / profile.active))
  }

  /// The blade's local yaw and tip distance are shared with the primitive presenter.
  var bladeAngle: Float {
    guard kind == .slash || kind == .sweep else { return 0 }
    switch phase {
    case .windup: return 0.15 + (-profile.halfAngle - 0.15) * phaseProgress
    case .active: return -profile.halfAngle + 2 * profile.halfAngle * phaseProgress
    case .recovery: return profile.halfAngle * (1 - phaseProgress) + 0.15 * phaseProgress
    }
  }

  var bladeReach: Float {
    guard kind == .thrust else { return profile.reach }
    switch phase {
    case .windup: return 2.05 - 0.5 * phaseProgress
    case .active: return 1.55 + 1.2 * phaseProgress
    case .recovery: return profile.reach - 0.7 * phaseProgress
    }
  }
}

struct DuelFighter: Equatable, Sendable {
  var position: SIMD2<Float>
  var location = DuelLocation()
  var yaw: Float
  var health: Float
  var stamina: Float = DuelSimulation.maxStamina
  var guarding = false
  var action: DuelAction?
  var hitFlash: Float = 0
  var stagger: Float = 0
  /// Simulation-owned portal history; copied with the opponent for presentation and Focus.
  var doorwayExposed = false
}

struct DuelOpponent: Equatable, Sendable {
  let id: Int
  let fighter: DuelFighter
}

/// Flat navigation intentionally keeps real 3D presentation separate from terrain complexity.
enum DuelArena {
  static let halfWidth: Float = 7
  static let halfDepth: Float = 5
  static let radius: Float = 0.38
  /// The agreed 45-degree camera yaw projects this ground direction horizontally.
  static let screenRight = simd_normalize(SIMD2<Float>(1, -1))
  static let heroSpawn = SIMD2<Float>(0, 2.5)
  static let enemySpawn = SIMD2<Float>(0, -1.5)
  static let obstacles: [PartyMotion.Box] = [
    .init(minimum: [-8, -6], maximum: [-7, 6]),
    .init(minimum: [7, -6], maximum: [8, 6]),
    .init(minimum: [-8, -6], maximum: [8, -5]),
    .init(minimum: [-8, 5], maximum: [8, 6]),
    .init(minimum: [-5, -1.5], maximum: [-4.2, -0.7]),
    .init(minimum: [4.2, 0.7], maximum: [5, 1.5]),
  ]
}

/// A small, scenery-clear route made only from the sentry's own resolved travel.
struct SentryReturnPath: Sendable {
  static let capacity = 64
  private(set) var points: [SIMD2<Float>]

  init(home: SIMD2<Float>) { points = [home] }

  mutating func record(
    from start: SIMD2<Float>, to end: SIMD2<Float>, collision: PartyMotion
  ) -> Bool {
    if let visible = points.firstIndex(where: { collision.canTraverse(from: $0, to: end) }) {
      points.removeSubrange((visible + 1)..<points.count)
      return true
    }
    guard points.count < Self.capacity else { return false }
    points.append(start)
    return true
  }

  func target(from position: SIMD2<Float>, collision: PartyMotion) -> SIMD2<Float> {
    points.first { collision.canTraverse(from: position, to: $0) } ?? position
  }
}

/// One hero clock and persistent opponents. No scene objects, device input or feedback playback.
struct DuelSimulation: Sendable {
  static let fixedStep: Float = 1 / 120
  static let heroMaxHealth: Float = 100
  static let enemyMaxHealth: Float = 168
  static let maxStamina: Float = 100
  static let movementSpeed: Float = 2.8
  static let sprintSpeed: Float = 4.2
  static let sprintStaminaPerSecond: Float = 20
  static let bufferWindow: Float = 0.15
  static let hitFlashDuration: Float = 0.16
  static let guardBreakStaggerDuration: Float = 0.5
  static let doorwayExposureClearance: Float = 0.3

  private struct BufferedAction: Sendable {
    let kind: DuelAction.Kind
    let direction: SIMD2<Float>
    var remaining: Float
  }

  private struct Opponent: Sendable {
    let id: Int
    var fighter: DuelFighter
    let home: SIMD2<Float>
    let leash: Float
    var enabled = true
    var cooldown: Float = 1.1
    var nextAttack: DuelAction.Kind
    var approachSide: Float = 0
    var approachTime: Float = 0
    var returnPath: SentryReturnPath
    var returning = false
  }

  private(set) var hero: DuelFighter
  private var enemies: [Opponent] = []
  private let initialEnemy: DuelFighter
  private var space: DuelSpace
  private var heroInterior = InteriorMembership()
  private(set) var outcome: DuelOutcome = .fighting
  private(set) var isFocused = false
  private var focusedID: Int?
  private var actionTargetID: Int?
  private var heroHitTargets: Set<Int> = []
  private(set) var elapsed: Float = 0
  private(set) var hitsLanded = 0
  private(set) var hitsTaken = 0
  private(set) var blocks = 0
  private(set) var evasions = 0
  private(set) var guardBreaks = 0
  private(set) var opponentAttackCounts: [Int: Int] = [:]
  private var events: [DuelEvent] = []
  private var buffered: BufferedAction?
  private var staminaDelay: Float = 0
  private var sprintNeedsRelease = false
  private(set) var isSprinting = false
  private let endsOnEnemyDefeat: Bool

  var opponents: [DuelOpponent] {
    enemies.filter { $0.enabled && $0.fighter.health > 0 }
      .map { DuelOpponent(id: $0.id, fighter: $0.fighter) }
  }
  var defeatedOpponentIDs: Set<Int> {
    Set(enemies.filter { $0.fighter.health == 0 }.map(\.id))
  }
  var primaryOpponentID: Int? {
    guard let index = primaryIndex, enemies[index].enabled, enemies[index].fighter.health > 0 else {
      return nil
    }
    return enemies[index].id
  }
  var enemy: DuelFighter {
    primaryIndex.map { enemies[$0].fighter } ?? enemies.first?.fighter ?? initialEnemy
  }
  var enemyEnabled: Bool { enemies.contains { $0.enabled && $0.fighter.health > 0 } }
  var canFocusEnemy: Bool { nearestFocusIndex != nil }
  var heroInsideBuilding: Bool { isHouse && heroInterior.inside }

  private var isHouse: Bool {
    if case .house = space { return true }
    return false
  }
  private var collision: PartyMotion { space.collision(at: hero.location) }
  private var primaryIndex: Int? {
    if isFocused, let id = focusedID,
      let index = enemies.firstIndex(where: { $0.id == id && $0.enabled && $0.fighter.health > 0 })
    {
      return index
    }
    if hero.action != nil, let id = actionTargetID,
      let index = enemies.firstIndex(where: { $0.id == id && $0.enabled && $0.fighter.health > 0 })
    {
      return index
    }
    return nearestFocusIndex
      ?? enemies.indices.filter {
        enemies[$0].enabled && enemies[$0].fighter.health > 0
      }.min { distance(to: enemies[$0].fighter) < distance(to: enemies[$1].fighter) }
  }
  private var nearestFocusIndex: Int? {
    enemies.indices.filter { focusEligible(enemies[$0]) }.min {
      distance(to: enemies[$0].fighter) < distance(to: enemies[$1].fighter)
    }
  }
  private func distance(to fighter: DuelFighter) -> Float {
    let height =
      fighter.location.elevation(at: fighter.position)
      - hero.location.elevation(at: hero.position)
    return simd_length_squared(fighter.position - hero.position) + height * height
  }
  private func focusEligible(_ opponent: Opponent) -> Bool {
    opponent.enabled && opponent.fighter.health > 0 && outcome == .fighting
      && (isHouse || simd_distance(hero.position, opponent.home) <= opponent.leash)
      && canEngage(opponent.fighter)
      && contactIsClear(from: hero, to: opponent.fighter)
  }

  /// A cut exterior never grants combat access to a sealed room. An alerted guard still
  /// pursues normally, becoming exposed through a real doorway before its next wind-up.
  func canEngage(_ fighter: DuelFighter) -> Bool {
    guard isHouse,
      !heroInsideBuilding,
      DungeonLayout.interiorContains(fighter.position, level: fighter.location.level)
    else { return true }
    return touchingOnGround(from: hero, to: fighter)
      || ((fighter.doorwayExposed
        || DungeonLayout.isExposedAtExteriorDoor(fighter.position, level: fighter.location.level))
        && space.canContact(from: hero, to: fighter))
  }

  private func contactIsClear(from actor: DuelFighter, to target: DuelFighter) -> Bool {
    space.canContact(from: actor, to: target) || touchingOnGround(from: actor, to: target)
  }

  /// Touching bodies need not fit another whole body along their centre line, including
  /// around an outdoor jamb. The thin segment still respects walls, gates and stair holes.
  private func touchingOnGround(from actor: DuelFighter, to target: DuelFighter) -> Bool {
    guard isHouse, actor.location.level == .ground, target.location.level == .ground,
      actor.location.stair == nil, target.location.stair == nil
    else { return false }
    // The resolver stops a small fraction before touching; allow 0.1 mm of stored-step error.
    let reach = 2 * DuelArena.radius + PartyMotion.skin + 0.0001
    return simd_distance_squared(actor.position, target.position) <= reach * reach
      && space.collision(at: actor.location).hasClearSegment(
        from: actor.position, to: target.position)
  }

  func hasClearPath(to point: SIMD2<Float>) -> Bool {
    collision.canTraverse(from: hero.position, to: point)
  }

  init(
    heroPosition: SIMD2<Float> = DuelArena.heroSpawn,
    enemyPosition: SIMD2<Float> = DuelArena.enemySpawn,
    heroYaw: Float = 0,
    heroLocation: DuelLocation = .init(), enemyLocation: DuelLocation = .init(),
    obstacles: [PartyMotion.Box] = DuelArena.obstacles,
    enemyHome: SIMD2<Float> = DuelArena.enemySpawn,
    enemyLeash: Float = 5.5, enemyEnabled: Bool = true, endsOnEnemyDefeat: Bool = true
  ) {
    hero = DuelFighter(
      position: heroPosition, location: heroLocation, yaw: heroYaw, health: Self.heroMaxHealth)
    initialEnemy = DuelFighter(
      position: enemyPosition, location: enemyLocation, yaw: .pi, health: Self.enemyMaxHealth)
    space = .flat(obstacles)
    self.endsOnEnemyDefeat = endsOnEnemyDefeat
    if enemyEnabled {
      enemies = [
        Opponent(
          id: 0, fighter: initialEnemy, home: enemyHome, leash: enemyLeash,
          nextAttack: .sweep, returnPath: SentryReturnPath(home: enemyHome))
      ]
    }
  }

  mutating func reset() { self = DuelSimulation() }

  /// Alerting another guard retains the one hero, every opponent and the existing clock.
  mutating func beginEncounter(
    at home: SIMD2<Float>, leash: Float, firstAttack: DuelAction.Kind,
    id: Int = 0, level: DungeonLayout.Level = .ground
  ) {
    guard outcome == .fighting else { return }
    if let existing = enemies.firstIndex(where: { $0.id == id }) {
      guard !isHouse, !enemies[existing].enabled else { return }
      enemies.remove(at: existing)
    }
    if !enemyEnabled {
      isFocused = false
      focusedID = nil
    }
    var fighter = DuelFighter(
      position: home, yaw: Movement.yaw(towards: hero.position - home), health: Self.enemyMaxHealth)
    fighter.location = DuelLocation(level: level)
    fighter.doorwayExposed = doorwayExposure(for: fighter)
    enemies.append(
      Opponent(
        id: id, fighter: fighter, home: home, leash: leash, nextAttack: firstAttack,
        returnPath: SentryReturnPath(home: home)))
    enemies.sort { $0.id < $1.id }
  }

  mutating func useHouse(shortcutOpen: Bool) {
    space = .house(shortcutOpen: shortcutOpen)
    updateHeroInterior()
  }

  mutating func setObstacles(_ obstacles: [PartyMotion.Box]) {
    space = .flat(obstacles)
    heroInterior = InteriorMembership()
    updateDoorwayExposure()
  }

  /// Only the flat control fixture resets a leashed opponent. House threats persist for life.
  mutating func endEncounter() {
    guard !isHouse, outcome == .fighting, enemyEnabled,
      enemies.allSatisfy({ !$0.enabled || $0.fighter.action == nil })
    else { return }
    for index in enemies.indices {
      enemies[index].enabled = false
      enemies[index].returnPath = SentryReturnPath(home: enemies[index].home)
      enemies[index].returning = false
    }
    isFocused = false
    focusedID = nil
    buffered = nil
  }

  mutating func heal(_ amount: Float) -> Float {
    guard outcome == .fighting, amount.isFinite, amount > 0 else { return 0 }
    let before = hero.health
    hero.health = min(Self.heroMaxHealth, before + amount)
    return hero.health - before
  }

  mutating func complete() {
    guard outcome == .fighting else { return }
    finish(.won)
  }

  /// Interruptions do not grant a fresh enemy attack or erase an owed recovery. The owning
  /// world freezes this simulation and requires released input before any further step.
  mutating func interrupt() {
    buffered = nil
    hero.guarding = false
    isSprinting = false
    sprintNeedsRelease = true
    events.removeAll(keepingCapacity: true)
  }

  mutating func takeEvents() -> [DuelEvent] {
    let result = events
    events.removeAll(keepingCapacity: true)
    return result
  }

  /// The production world already supplies fixed steps. Bounded subdivision also makes direct
  /// callers cross contact/evasion windows correctly rather than skipping them on a slow frame.
  mutating func step(_ command: DuelCommand, deltaTime: Float) {
    guard deltaTime.isFinite, deltaTime > 0, outcome == .fighting else { return }
    var remaining = min(deltaTime, 0.25)
    var input = command
    while remaining > 0.000001, outcome == .fighting {
      let dt = min(remaining, Self.fixedStep)
      tick(input, dt: dt)
      input.attackPressed = false
      input.dodgePressed = false
      input.focusPressed = false
      remaining -= dt
    }
  }

  private mutating func tick(_ command: DuelCommand, dt: Float) {
    elapsed += dt
    updateDoorwayExposure()
    if isFocused, !enemies.contains(where: { $0.id == focusedID && focusEligible($0) }) {
      isFocused = false
      focusedID = nil
    }
    if command.focusPressed {
      if isFocused {
        isFocused = false
        focusedID = nil
      } else if let index = nearestFocusIndex {
        isFocused = true
        focusedID = enemies[index].id
      }
      buffered = nil
    }
    hero.hitFlash = max(0, hero.hitFlash - dt)
    for index in enemies.indices {
      enemies[index].fighter.hitFlash = max(0, enemies[index].fighter.hitFlash - dt)
    }
    hero.stagger = max(0, hero.stagger - dt)
    staminaDelay = max(0, staminaDelay - dt)
    if var pending = buffered {
      pending.remaining -= dt
      buffered = pending.remaining > 0 ? pending : nil
    }

    moveHero(command, dt: dt)
    updateHeroInterior()
    // Selecting a facing mode consumes simultaneous future combat, without cancelling an
    // existing committed swing or its owed recovery.
    if !command.focusPressed { chooseHeroAction(command) }
    for index in enemies.indices where enemies[index].enabled && enemies[index].fighter.health > 0 {
      var opponent = enemies[index]
      chooseEnemyAction(&opponent, dt: dt)
      enemies[index] = opponent
    }
    advanceActions(dt: dt)
    updateHeroInterior()
    resolveContacts()
    finishActions()

    if hero.action == nil, !command.guardHeld, !isSprinting, hero.stagger == 0, staminaDelay == 0 {
      hero.stamina = min(Self.maxStamina, hero.stamina + 37 * dt)
    }
  }

  private mutating func updateHeroInterior() {
    guard isHouse else { return }
    updateDoorwayExposure()
    heroInterior.update(position: hero.position, level: hero.location.level)
    if isFocused, !enemies.contains(where: { $0.id == focusedID && focusEligible($0) }) {
      isFocused = false
      focusedID = nil
    }
  }

  private func doorwayExposure(for fighter: DuelFighter) -> Bool {
    guard isHouse, fighter.health > 0, fighter.location.stair == nil else { return false }
    return DungeonLayout.isExposedAtExteriorDoor(
      fighter.position, level: fighter.location.level,
      retention: fighter.doorwayExposed ? Self.doorwayExposureClearance : 0)
  }

  private mutating func updateDoorwayExposure() {
    for index in enemies.indices {
      let exposed = doorwayExposure(for: enemies[index].fighter)
      enemies[index].fighter.doorwayExposed = exposed
    }
  }

  private mutating func moveHero(_ command: DuelCommand, dt: Float) {
    isSprinting = false
    if !command.sprintHeld { sprintNeedsRelease = false }
    hero.guarding =
      command.guardHeld && hero.action == nil && hero.stagger == 0 && hero.stamina > 0
    guard hero.action == nil, hero.stagger == 0 else { return }
    let direction = Self.validMovement(command.movement)
    let moving = simd_length_squared(direction) > Movement.deadZone * Movement.deadZone
    let canSprint =
      command.sprintHeld && !sprintNeedsRelease && moving
      && !command.guardHeld && !command.attackPressed && !command.dodgePressed && hero.stamina > 0
    let speed =
      hero.guarding
      ? Self.movementSpeed * 0.4
      : canSprint ? Self.sprintSpeed : Self.movementSpeed
    let before = hero.position
    hero = moved(hero, delta: direction * speed * dt)
    if canSprint, simd_distance_squared(before, hero.position) > 0.00000001 {
      isSprinting = true
      hero.stamina = max(0, hero.stamina - Self.sprintStaminaPerSecond * dt)
      staminaDelay = 0.35
      if hero.stamina == 0 { sprintNeedsRelease = true }
    }
    let facing =
      isFocused && !isSprinting ? enemy.position - hero.position : hero.guarding ? .zero : direction
    if simd_length_squared(facing) > 0.0001 {
      hero.yaw = Movement.turn(
        from: hero.yaw, towards: Movement.yaw(towards: facing), limit: 5 * .pi * dt)
    }
  }

  private mutating func chooseHeroAction(_ command: DuelCommand) {
    // Dodge takes a simultaneous attack. Held guard suppresses attacks and their buffering.
    let moving = Self.validMovement(command.movement)
    let direction =
      simd_length_squared(moving) > 0.0001
      ? simd_normalize(moving) : Movement.facing(yaw: hero.yaw)
    var requested: BufferedAction?
    if command.dodgePressed {
      requested = BufferedAction(
        kind: .dodge, direction: direction, remaining: Self.bufferWindow + Self.fixedStep)
    } else if command.guardHeld {
      // Guard suppresses attacks, but an already accepted dodge keeps its higher priority
      // through the recovery handoff after the fresh Dodge edge has been consumed.
      guard buffered?.kind == .dodge else {
        buffered = nil
        return
      }
    } else if command.attackPressed {
      requested = BufferedAction(
        kind: .slash, direction: direction,
        remaining: Self.bufferWindow + Self.fixedStep)
    }

    if let action = hero.action {
      if let requested, action.phase == .recovery,
        action.duration - action.elapsed <= Self.bufferWindow
      {
        buffered = requested
      }
      return
    }
    guard hero.stagger == 0 else { return }
    guard let wanted = requested ?? buffered else { return }
    buffered = nil
    // A queued focused slash takes the current bounded facing at acceptance. After that,
    // its direction is committed, while a dodge always keeps its requested travel direction.
    let acceptedDirection =
      wanted.kind == .slash && isFocused ? Movement.facing(yaw: hero.yaw) : wanted.direction
    let action = DuelAction(kind: wanted.kind, direction: acceptedDirection)
    guard hero.stamina >= action.profile.stamina else { return }
    hero.stamina -= action.profile.stamina
    staminaDelay = 0.6
    hero.guarding = false
    actionTargetID = primaryOpponentID
    heroHitTargets.removeAll(keepingCapacity: true)
    hero.action = action
    #if DEBUG
      emit(.actionStarted(.hero, action.kind))
    #endif
    if wanted.kind == .slash { hero.yaw = Movement.yaw(towards: acceptedDirection) }
  }

  private mutating func chooseEnemyAction(_ opponent: inout Opponent, dt: Float) {
    guard opponent.enabled, opponent.fighter.action == nil else { return }
    opponent.cooldown = max(0, opponent.cooldown - dt)
    let offset = hero.position - opponent.fighter.position
    let distance = simd_length(offset)
    let touchingHero = touchingOnGround(from: opponent.fighter, to: hero)
    let connected =
      canEngage(opponent.fighter)
      && contactIsClear(from: opponent.fighter, to: hero)
    if !isHouse, opponent.returning,
      simd_distance(opponent.fighter.position, opponent.home) < 0.1
    {
      opponent.returning = false
    }
    let leashed =
      !isHouse
      && (opponent.returning || simd_distance(hero.position, opponent.home) > opponent.leash)
    let goal: SIMD2<Float>
    if leashed {
      goal = opponent.returnPath.target(
        from: opponent.fighter.position, collision: space.collision(at: opponent.fighter.location))
    } else if touchingHero {
      goal = hero.position
    } else if isHouse {
      goal = space.waypoint(from: opponent.fighter, to: hero) ?? opponent.fighter.position
    } else {
      goal = hero.position
    }
    let facing = goal - opponent.fighter.position
    if simd_length_squared(facing) > 0.001 {
      opponent.fighter.yaw = Movement.turn(
        from: opponent.fighter.yaw, towards: Movement.yaw(towards: facing), limit: 4 * dt)
    }
    let attackDistance: Float = opponent.nextAttack == .sweep ? 1.9 : 2.45
    var wanted = facing
    var approachReady = false
    if leashed || !connected || distance > attackDistance + 1 {
      opponent.approachSide = 0
      opponent.approachTime = 0
    } else if touchingHero {
      opponent.approachSide = 0
      opponent.approachTime = 0
      approachReady = true
    } else {
      // Each guard owns its short lateral attempt and committed attack independently.
      opponent.approachTime += dt
      let target = enemyLateralTarget(&opponent, distance: attackDistance * 0.8)
      let lateral = abs(simd_dot(opponent.fighter.position - hero.position, DuelArena.screenRight))
      let separated = lateral >= attackDistance * 0.6 && lateral / max(distance, 0.0001) >= 0.85
      if !separated, opponent.approachTime < 1.25, let target {
        wanted = target - opponent.fighter.position
      } else {
        approachReady = true
      }
    }
    if !leashed, connected, distance > 0.0001, distance <= attackDistance,
      opponent.cooldown == 0, approachReady,
      simd_dot(Movement.facing(yaw: opponent.fighter.yaw), offset / distance) > 0.94
    {
      opponent.fighter.action = DuelAction(kind: opponent.nextAttack, direction: offset / distance)
      #if DEBUG
        emit(.actionStarted(.enemy, opponent.nextAttack))
      #endif
      opponent.fighter.yaw = Movement.yaw(towards: offset)
      opponent.approachSide = 0
      opponent.approachTime = 0
    } else if simd_length(wanted)
      > (leashed || !connected ? 0.0001 : (!approachReady ? 0.1 : attackDistance * 0.9))
    {
      let speed: Float = leashed ? 1.2 : 1.6
      let delta = simd_normalize(wanted) * speed * dt
      moveEnemy(
        &opponent, delta: simd_length(delta) > simd_length(wanted) ? wanted : delta)
    }
  }

  private mutating func enemyLateralTarget(
    _ opponent: inout Opponent, distance: Float
  ) -> SIMD2<Float>? {
    let right = DuelArena.screenRight * distance
    if opponent.approachSide == 0 {
      let nearer: Float = simd_dot(opponent.fighter.position - hero.position, right) >= 0 ? 1 : -1
      for side in [nearer, -nearer] {
        let target = enemyLateralSlot(distance: distance, side: side)
        if canApproach(opponent, target) {
          opponent.approachSide = side
          return target
        }
      }
      return nil
    }
    let target = enemyLateralSlot(distance: distance, side: opponent.approachSide)
    return canApproach(opponent, target) ? target : nil
  }

  private func enemyLateralSlot(distance: Float, side: Float) -> SIMD2<Float> {
    let delta = DuelArena.screenRight * distance * side
    return isFocused
      ? collision.resolve(start: hero.position, delta: delta) : hero.position + delta
  }

  private func canApproach(_ opponent: Opponent, _ target: SIMD2<Float>) -> Bool {
    guard simd_distance(hero.position, target) > DuelArena.radius * 2 + PartyMotion.skin,
      space.collision(at: opponent.fighter.location).canTraverse(
        from: opponent.fighter.position, to: target)
    else { return false }
    return simd_distance(
      moved(opponent.fighter, delta: target - opponent.fighter.position, excluding: opponent.id)
        .position,
      target) < 0.002
  }

  private mutating func advanceActions(dt: Float) {
    if var action = hero.action {
      if action.kind == .dodge {
        let travelEnd = action.profile.windup + action.profile.active
        let travel = max(0, min(action.elapsed + dt, travelEnd) - min(action.elapsed, travelEnd))
        hero = moved(hero, delta: action.direction * (1.7 / travelEnd) * travel)
      }
      action.previousElapsed = action.elapsed
      action.elapsed += dt
      if action.kind != .dodge, action.previousElapsed < action.profile.windup,
        action.elapsed >= action.profile.windup
      {
        emit(.swung(.hero))
      }
      hero.action = action
    }
    for index in enemies.indices where enemies[index].enabled {
      var opponent = enemies[index]
      if var action = opponent.fighter.action {
        let travel =
          action.lungeTravel(at: action.elapsed + dt) - action.lungeTravel(at: action.elapsed)
        if travel > 0, canEngage(opponent.fighter) {
          moveEnemy(&opponent, delta: action.direction * travel, sliding: false)
        }
        action.previousElapsed = action.elapsed
        action.elapsed += dt
        if action.previousElapsed < action.profile.windup, action.elapsed >= action.profile.windup {
          opponentAttackCounts[opponent.id, default: 0] += 1
          emit(.swung(.enemy))
        }
        opponent.fighter.action = action
      }
      enemies[index] = opponent
    }
  }

  private mutating func resolveContacts() {
    // Sample every contact before applying any defeat, so simultaneous trades remain real.
    let living = enemies.indices.filter { enemies[$0].enabled && enemies[$0].fighter.health > 0 }
    let heroContacts = living.filter {
      !heroHitTargets.contains(enemies[$0].id)
        && contact(from: hero, to: enemies[$0].fighter, ignorePreviousHit: true)
    }
    let enemyContacts = living.filter { contact(from: enemies[$0].fighter, to: hero) }
      .map { (index: $0, fighter: enemies[$0].fighter) }
    for index in heroContacts {
      heroHitTargets.insert(enemies[index].id)
      hero.action?.contacted = true
      enemies[index].fighter.health = max(
        0, enemies[index].fighter.health - (hero.action?.profile.damage ?? 0))
      enemies[index].fighter.hitFlash = Self.hitFlashDuration
      hitsLanded += 1
      emit(.hit(.enemy))
    }
    for hit in enemyContacts {
      enemies[hit.index].fighter.action?.contacted = true
      if hero.action?.isInvulnerable == true {
        evasions += 1
        emit(.evaded)
      } else if blocksEnemy(hit.fighter) {
        let cost = hit.fighter.action?.profile.stamina ?? 0
        staminaDelay = 0.65
        if hero.stamina >= cost {
          hero.stamina -= cost
          blocks += 1
          emit(.blocked)
        } else {
          hero.stamina = 0
          hero.guarding = false
          hero.stagger = Self.guardBreakStaggerDuration
          guardBreaks += 1
          emit(.guardBroken)
          damageHero(from: hit.fighter)
        }
      } else {
        damageHero(from: hit.fighter)
      }
    }
    for index in living where enemies[index].fighter.health == 0 {
      enemies[index].enabled = false
      enemies[index].fighter.action = nil
      enemies[index].fighter.doorwayExposed = false
      if focusedID == enemies[index].id {
        focusedID = nil
        isFocused = false
      }
    }
    if hero.health == 0 {
      finish(.lost)
    } else if !enemyEnabled, !living.isEmpty {
      isFocused = false
      focusedID = nil
      buffered = nil
      if endsOnEnemyDefeat { finish(.won) }
    }
  }

  private mutating func finish(_ result: DuelOutcome) {
    outcome = result
    isFocused = false
    focusedID = nil
    actionTargetID = nil
    heroHitTargets.removeAll(keepingCapacity: true)
    hero.action = nil
    for index in enemies.indices { enemies[index].fighter.action = nil }
    hero.guarding = false
    buffered = nil
    emit(.finished(result))
  }

  private func contact(
    from attacker: DuelFighter, to target: DuelFighter, ignorePreviousHit: Bool = false
  ) -> Bool {
    guard let action = attacker.action, action.kind != .dodge,
      canEngage(attacker), canEngage(target),
      !action.contacted || ignorePreviousHit,
      action.elapsed >= action.profile.windup,
      action.previousElapsed < action.profile.windup + action.profile.active
    else { return false }
    let difference = target.position - attacker.position
    let distance = simd_length(difference)
    guard distance <= action.bladeReach + DuelArena.radius,
      contactIsClear(from: attacker, to: target)
    else { return false }
    // Include the target disc's silhouette at the edge of the arc, rather than requiring its
    // centre to be inside a visual sword sweep. Close targets still require correct facing.
    let padding = asin(min(1, DuelArena.radius / max(distance, DuelArena.radius)))
    if distance < 0.0001 { return true }
    let relative =
      (Movement.yaw(towards: difference) - Movement.yaw(towards: action.direction))
      .remainder(dividingBy: 2 * .pi)
    if action.kind == .thrust { return abs(relative) <= action.profile.halfAngle + padding }
    let before = max(0, (action.previousElapsed - action.profile.windup) / action.profile.active)
    let after = min(1, (action.elapsed - action.profile.windup) / action.profile.active)
    let start = -action.profile.halfAngle + 2 * action.profile.halfAngle * before
    let end = -action.profile.halfAngle + 2 * action.profile.halfAngle * after
    return relative + padding >= start && relative - padding <= end
  }

  private func blocksEnemy(_ attacker: DuelFighter) -> Bool {
    guard hero.guarding else { return false }
    let threat = attacker.position - hero.position
    let distance = simd_length(threat)
    return distance > 0.0001
      && simd_dot(Movement.facing(yaw: hero.yaw), threat / distance) >= cos(.pi * 0.36)
  }

  private mutating func damageHero(from attacker: DuelFighter) {
    hero.health = max(0, hero.health - (attacker.action?.profile.damage ?? 0))
    hero.hitFlash = Self.hitFlashDuration
    hitsTaken += 1
    emit(.hit(.hero))
  }

  private mutating func finishActions() {
    if let action = hero.action, action.elapsed >= action.duration {
      hero.action = nil
      actionTargetID = nil
      heroHitTargets.removeAll(keepingCapacity: true)
    }
    for index in enemies.indices {
      if let action = enemies[index].fighter.action, action.elapsed >= action.duration {
        enemies[index].nextAttack = action.kind == .sweep ? .thrust : .sweep
        enemies[index].fighter.action = nil
        enemies[index].cooldown = 0.35
      }
    }
  }

  private func moved(
    _ fighter: DuelFighter, delta: SIMD2<Float>, excluding id: Int? = nil, sliding: Bool = true
  ) -> DuelFighter {
    let start = fighter.position
    var location = fighter.location
    let resolved = space.move(from: start, location: &location, delta: delta, sliding: sliding)
    var candidate = resolved
    var blockers = enemies.filter {
      $0.enabled && $0.fighter.health > 0 && $0.id != id
    }.map(\.fighter)
    if id != nil { blockers.append(hero) }
    for other in blockers {
      let overlapsSurface =
        space.sameSurface(fighter.location, at: start, other.location, at: other.position)
        || space.sameSurface(location, at: candidate, other.location, at: other.position)
      if overlapsSurface {
        candidate = avoidingBody(from: start, to: candidate, other: other.position)
      }
    }
    if candidate != resolved {
      // A body may stop travel before a landing. Re-resolve the shortened leg so position
      // and storey/ramp ownership commit together rather than handing over an unmoved body.
      location = fighter.location
      candidate = space.move(
        from: start, location: &location, delta: candidate - start, sliding: false)
    }
    var result = fighter
    result.position = candidate
    result.location = location
    return result
  }

  private func avoidingBody(
    from start: SIMD2<Float>, to candidate: SIMD2<Float>, other: SIMD2<Float>
  ) -> SIMD2<Float> {
    let displacement = candidate - start
    let offset = start - other
    let radius = DuelArena.radius * 2 + PartyMotion.skin
    let a = simd_length_squared(displacement)
    guard a > 0 else { return start }
    let b = simd_dot(offset, displacement)
    let c = simd_length_squared(offset) - radius * radius
    if c <= 0 { return b >= 0 ? candidate : start }
    let discriminant = b * b - a * c
    guard b < 0, discriminant >= 0 else { return candidate }
    let fraction = (-b - sqrt(discriminant)) / a
    return fraction >= 0 && fraction <= 1
      ? start + displacement * max(0, fraction - 0.001) : candidate
  }

  private mutating func moveEnemy(
    _ opponent: inout Opponent, delta: SIMD2<Float>, sliding: Bool = true
  ) {
    var next = moved(opponent.fighter, delta: delta, excluding: opponent.id, sliding: sliding)
    guard simd_distance_squared(opponent.fighter.position, next.position) > 0 else { return }
    // The flat control keeps its tested return-home behaviour. House pursuit uses the
    // shared doorway/stair route and never resets a live guard at an old home leash.
    if !isHouse,
      !opponent.returnPath.record(
        from: opponent.fighter.position, to: next.position,
        collision: space.collision(at: opponent.fighter.location))
    {
      opponent.returning = true
      return
    }
    next.doorwayExposed = doorwayExposure(for: next)
    opponent.fighter = next
  }

  private mutating func emit(_ event: DuelEvent) {
    // Consumers normally drain every frame. A paused/unobserved scene cannot grow this queue.
    if events.count == 32 { events.removeFirst() }
    events.append(event)
  }

  private static func validMovement(_ movement: SIMD2<Float>) -> SIMD2<Float> {
    guard movement.x.isFinite, movement.y.isFinite else { return .zero }
    let length = simd_length(movement)
    return length > 1 ? movement / length : movement
  }
}
