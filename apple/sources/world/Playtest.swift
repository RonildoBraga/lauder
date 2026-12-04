#if DEBUG
  import Foundation
  import RealityKit
  import UIKit
  import simd

  /// Native command routes through the actual dungeon; never inject damage, poses or progress.
  @MainActor
  final class PlaytestRunner {
    enum Route: Sendable {
      case journey, defence, recovery, focus, sprint, lunge, shortcut, retreat, pursuit, pressure
      case wallContact, cutaway, recoveryDetour
    }
    private nonisolated static let journey = Route.journey
    private nonisolated static let defence = Route.defence
    private nonisolated static let recovery = Route.recovery
    private nonisolated static let focus = Route.focus
    private nonisolated static let sprint = Route.sprint
    private nonisolated static let lunge = Route.lunge
    private nonisolated static let shortcut = Route.shortcut
    private nonisolated static let retreat = Route.retreat
    private nonisolated static let pursuit = Route.pursuit
    private nonisolated static let pressure = Route.pressure
    private nonisolated static let wallContact = Route.wallContact
    private nonisolated static let cutaway = Route.cutaway
    private nonisolated static let recoveryDetour = Route.recoveryDetour
    nonisolated static let scenarios: [(String, Route)] = [
      ("outdoor-journey", journey),
      ("outdoor-defence", defence),
      ("outdoor-recovery", recovery),
      ("outdoor-focus", focus),
      ("outdoor-sprint", sprint),
      ("outdoor-lunge", lunge),
      ("outdoor-shortcut", shortcut),
      ("outdoor-retreat", retreat),
      ("outdoor-pursuit", pursuit),
      ("outdoor-pressure", pressure),
      ("outdoor-wall-contact", wallContact),
      ("outdoor-cutaway", cutaway),
      ("outdoor-recovery-detour", recoveryDetour),
    ]
    nonisolated static var scenarioNames: [String] { scenarios.map(\.0) }

    struct Metrics: Codable {
      let mean: Double
      let p99: Double
      let max: Double

      init(_ samples: [Double]) {
        let ordered = samples.sorted()
        mean = samples.isEmpty ? 0 : samples.reduce(0, +) / Double(samples.count)
        max = ordered.last ?? 0
        p99 =
          ordered.isEmpty ? 0 : ordered[min(ordered.count - 1, Int(Double(ordered.count) * 0.99))]
      }
    }

    struct Mark: Codable {
      let name: String
      let time: Float
    }

    struct Summary: Codable {
      let scenario: String
      let passed: Bool
      let seconds: Float
      let stepsCompleted: Int
      let steps: Int
      let frames: Int
      let failures: [String]
      let frameMilliseconds: Metrics
      let simulationMilliseconds: Metrics
      let outcome: String
      let heroHealth: Float
      let enemyHealth: Float
      let stamina: Float
      let heroHits: Int
      let blocks: Int
      let evasions: Int
      let retries: Int
      let focused: Bool
      let cameraPitch: Float
      let cameraOffset: [Float]
      let cameraProjection: String
      let orthographicHeight: Float?
      let warningsShown: [String]
      let windupsObserved: Int
      let windupsWarned: Int
      let encountersCleared: [Int]
      let shortcutOpen: Bool
      let healingUsed: Bool
      let suppliesRecovered: Bool
      let marks: [Mark]
      let levelsVisited: [Int]
      let minimumElevation: Float
      let maximumElevation: Float
      let roofHiddenFrames: Int
      let cutawayFrames: Int
      let visualStyle: String
      let renderer: String
      let sceneSpriteFrames: Int
      let houseSpritePieces: Int
      let sceneSpriteRGBABytes: Int
      let sentryResourceFamilies: Int
      let gripMeasurement: String
      let heroClips: [String]
      let enemyClips: [String]
      let heldBasePoseFrames: Int
      let changedBasePoseFrames: Int
      let maximumRightGripGap: Float
      let maximumLeftGripGap: Float
      let heroEnabledFrames: Int
      let naturalGripGatePassed: Bool
      let maximumActiveEnemies: Int
      let attackingEnemyIDs: [Int]
      let roomPursuerIDs: [Int]
      let roomAttackIDs: [Int]
    }

    let name: String
    let route: Route
    private(set) var summary: Summary?
    private(set) var frames = 0
    private var sceneSpriteFrames = 0
    private(set) var seconds: Float = 0
    private var stage = 0
    private var stageSeconds: Float = 0
    private var completed = 0
    private var waypoint = 0
    private var marks: [Mark] = []
    private var failures: [String] = []
    private var frameTimes: [Double] = []
    private var simulationTimes: [Double] = []
    private var frozenTime: Float = 0
    private var movementStart = SIMD2<Float>.zero
    private var retreating = false
    private var seenThreats: Set<String> = []
    private var seenWarnings: Set<String> = []
    private var previousEnemyActions: [Int: DuelAction] = [:]
    private var warnedEnemies: Set<Int> = []
    private var maximumActiveEnemies = 0
    private var attackingEnemyIDs: Set<Int> = []
    private var roomPursuerIDs: Set<Int> = []
    private var roomAttackIDs: Set<Int> = []
    private var windupsObserved = 0
    private var windupsWarned = 0
    private var folder: URL?
    private var orientation = "unknown"
    private var levelsVisited: Set<Int> = []
    private var minimumElevation: Float = 0
    private var maximumElevation: Float = 0
    private var roofHiddenFrames = 0
    private var cutawayFrames = 0
    private var normalTravel: Float = 0
    private var sprintStartStamina: Float = 0
    private var lungeOrigin = SIMD2<Float>.zero
    private var lungeDirection = SIMD2<Float>.zero
    private var sidestepDirection = SIMD2<Float>.zero
    private var lungeHealth: Float = 0
    private var lungeHits = 0
    private var heroClips: Set<String> = []
    private var enemyClips: Set<String> = []
    private var previousHeroPoseRevision: Int?
    private var heldBasePoseFrames = 0
    private var changedBasePoseFrames = 0
    private var maximumRightGripGap: Float = 0
    private var maximumLeftGripGap: Float = 0
    private var heroEnabledFrames = 0
    private var sawLandingThreat = false
    private var cutawayInterior: [Entity] = []
    private var cutawayArchitecture: [Entity] = []
    private var cutawayCap: Entity?

    var isFinished: Bool { summary != nil }
    var status: String {
      "\(name) · \(completed)/\(steps)" + (isFinished ? (failures.isEmpty ? " PASS" : " FAIL") : "")
    }
    private var steps: Int {
      switch route {
      case .journey: 8
      case .defence: 3
      case .recovery: 4
      case .focus: 5
      case .sprint: 5
      case .lunge: 4
      case .shortcut: 8
      case .retreat: 4
      case .pursuit: 4
      case .pressure: 4
      case .wallContact: 14
      case .cutaway: 6
      case .recoveryDetour: 7
      }
    }

    init?(scenario: String, recording: Bool = false) {
      guard let route = Self.scenarios.first(where: { $0.0 == scenario })?.1 else { return nil }
      name = scenario
      self.route = route
      if recording {
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
          .appendingPathComponent("playtest/\(scenario)", isDirectory: true)
        if let folder {
          do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try
              "seconds,heroX,heroZ,enemyX,enemyZ,heroHealth,enemyHealth,stamina,mode,focused,heroYaw,encounter,cleared,shortcut,healing,supplies,enemyAction,enemyPhase,warningVisible,warningTriangles,level,elevation,roofVisible,cutWalls,sprinting,visualStyle,heroDrawnYaw,heroBodyYaw,heroWeaponYaw,heroClip,heroPoseTime,heroPoseRevision,heroRightGripGap,heroLeftGripGap,heroEnabled,enemyDrawnYaw,enemyBodyYaw,enemyWeaponYaw,enemyClip,enemyPoseTime,enemyPoseRevision,enemyRightGripGap,enemyLeftGripGap,enemyEnabled,interiorVisible,houseCutHeight\n"
              .write(
                to: folder.appendingPathComponent("trace.csv"), atomically: true, encoding: .utf8)
            try "".write(
              to: folder.appendingPathComponent("marks.log"), atomically: true, encoding: .utf8)
            try "seconds,id,x,z,elevation,level,stair,health,action,phase,elapsed,visible,warning\n"
              .write(
                to: folder.appendingPathComponent("opponents.csv"), atomically: true,
                encoding: .utf8)
          } catch {
            failures.append("Could not prepare playtest evidence: \(error.localizedDescription)")
          }
        }
      }
    }

    func input(world: GameWorld) -> InputRules.Raw {
      guard !isFinished else { return .init() }
      if frames < 3 { return .init() }
      if world.run.outcome == .lost
        && !(route == .shortcut && stage == 4) && !(route == .pressure && stage == 4)
      {
        fail("The route lost its only attempt", world: world)
        return .init()
      }
      switch route {
      case .journey: return journeyInput(world)
      case .recoveryDetour: return recoveryDetourInput(world)
      case .defence: return defenceInput(world)
      case .recovery: return recoveryInput(world)
      case .focus: return focusInput(world)
      case .sprint: return sprintInput(world)
      case .lunge: return lungeInput(world)
      case .shortcut: return shortcutInput(world)
      case .retreat: return retreatInput(world)
      case .pursuit: return pursuitInput(world)
      case .pressure: return pressureInput(world)
      case .wallContact: return wallContactInput(world)
      case .cutaway: return cutawayInput(world)
      }
    }

    private func stick(towards direction: SIMD2<Float>) -> SIMD2<Float> {
      Movement.stick(towards: direction, cameraOffset: WorldCamera.offset)
    }

    /// Ordinary movement around the closed house: reduce behind it, restore on its visible sides.
    private func cutawayInput(_ world: GameWorld) -> InputRules.Raw {
      let section = WorldPresentationDefinition.shared.environment.section.definition
      let westX = (DungeonLayout.siteBounds.minimum.x + section.minimum[0]) / 2
      let halfBody = DuelArena.radius / sqrt(Float(2))
      let rayRatio = WorldCamera.offset.z / WorldCamera.offset.x
      // The full-height upper storey now reaches the west facade. Stay in the actual
      // west-side walking strip, then pass the roof's projected south edge. Even the
      // body's earliest ray at the west facade must clear it with restoration padding.
      let westClearance = SIMD2<Float>(
        westX,
        section.maximum[2]
          - (section.minimum[0] - westX - halfBody - SectionCutaway.restoreMargin) * rayRatio
          + halfBody + 0.25)
      let checkpoints: [(path: [SIMD2<Float>], name: String, reduced: Bool)] = [
        ([[5, 5.2], [3.2, 5.2], [3.2, -3]], "east exterior remains full", false),
        ([[3.2, -8.2], [-8, -8.2]], "north exterior reduces with interior sealed", true),
        ([[-19.2, -8.2], [-19.2, -5.5]], "west exterior reduces with interior sealed", true),
        ([[-19.8, -5.5]], "near west reduction remains stable while walking", true),
        ([westClearance], "west clearance restores the full exterior", false),
        ([[-22.5, 3.3], [-8, 3.3]], "south exterior remains full", false),
      ]
      let index = stage / 2
      let checkpoint = checkpoints[index]
      if stage.isMultiple(of: 2) {
        if var input = walk(world, through: checkpoint.path) {
          if index == 3 { input.stick *= 0.45 }
          return input
        }
        advance()
      } else {
        guard stageSeconds >= 0.65 else { return .init() }
        guard (world.cutawayLevels["house"] != nil) == checkpoint.reduced else {
          fail("Incorrect section reduction at \(checkpoint.name)", world: world)
          return .init()
        }
        guard world.sectionValidationErrors.isEmpty else {
          fail("Invalid cutaway registration: \(world.sectionValidationErrors)", world: world)
          return .init()
        }
        completed = index + 1
        mark(checkpoint.name)
        if completed == checkpoints.count { finish(world) } else { advance() }
      }
      return .init()
    }

    private func sealedExteriorIsValid(_ world: GameWorld) -> Bool {
      guard world.run.currentLevel == .ground, !world.run.isOnStairs,
        !DungeonLayout.buildingBounds.contains(world.run.hero.position),
        !world.interiorVisible, world.run.activeEncounter == nil
      else {
        fail("Cutaway route entered a room or activated an encounter", world: world)
        return false
      }
      if cutawayArchitecture.isEmpty {
        guard let environment = world.root.findEntity(named: "environment") else {
          fail("Cutaway route cannot find the environment", world: world)
          return false
        }
        func collect(_ entity: Entity) {
          if entity.components[ModelComponent.self] != nil { cutawayArchitecture.append(entity) }
          for child in entity.children { collect(child) }
        }
        collect(environment)
        cutawayCap = world.root.findEntity(named: "environment.section.house.cap")
        let data = WorldPresentationDefinition.shared
        var names = data.environment.section.pieces
          .filter { $0.role == "interior" }.map(\.node)
        for role in [
          "suppliesAvailable", "suppliesRecovered", "healingAvailable", "healingSpent",
          "shortcutControl",
        ] {
          guard let name = data.stage.bindings[role] else {
            fail("Cutaway route cannot find interior role \(role)", world: world)
            return false
          }
          names.append(name)
        }
        for name in names {
          guard let entity = world.root.findEntity(named: name) else {
            fail("Cutaway route cannot find interior piece \(name)", world: world)
            return false
          }
          cutawayInterior.append(entity)
        }
      }
      if let leaked = cutawayInterior.first(where: \.isEnabledInHierarchy) {
        fail("Outside cutaway exposed \(leaked.name)", world: world)
        return false
      }
      guard let cutawayCap,
        cutawayCap.isEnabledInHierarchy == (world.cutawayLevels["house"] != nil)
      else {
        fail("House reduction and its opaque cap disagree", world: world)
        return false
      }
      for entity in cutawayArchitecture where entity.isEnabledInHierarchy {
        var ancestor: Entity? = entity
        while let current = ancestor {
          guard (current.components[OpacityComponent.self]?.opacity ?? 1) == 1 else {
            fail("Outside architecture became transparent: \(entity.name)", world: world)
            return false
          }
          ancestor = current.parent
        }
      }
      return true
    }

    /// Push into the actual solid wall, release and repeat, then slide through changing gaits.
    private func wallContactInput(_ world: GameWorld) -> InputRules.Raw {
      let hero = world.run.hero.position
      guard
        let eastWall = DungeonLayout.groundWalls.first(where: {
          $0.role == .shell && $0.bounds.minimum.x >= DungeonLayout.buildingBounds.maximum.x - 0.001
            && $0.bounds.minimum.y <= -2 && $0.bounds.maximum.y >= -2
        })
      else {
        fail("Wall-contact route cannot find its solid east-wall target", world: world)
        return .init()
      }
      let contact = eastWall.bounds.maximum.x + DuelArena.radius + PartyMotion.skin
      switch stage {
      case 0:
        if let input = walk(world, through: [[5, 5.2], [3.2, 5.2], [3.2, -2]]) { return input }
        completed = 1
        mark("east exterior approached without entering the doorway")
        advance()
      case 1:
        if hero.x > contact + 0.003 { return .init(stick: stick(towards: [-1, 0])) }
        movementStart = hero
        completed = 2
        mark("actual collision contact reached")
        advance()
      case 2, 4:
        guard simd_distance(hero, movementStart) < 0.02 else {
          fail("Inward pressure moved through the solid exterior wall", world: world)
          return .init()
        }
        if stageSeconds < 1.5 { return .init(stick: stick(towards: [-1, 0])) }
        completed = stage + 1
        mark(
          stage == 2
            ? "sustained inward stick remains stopped at wall"
            : "repeated inward stick remains stopped at wall")
        advance()
      case 3:
        guard simd_distance(hero, movementStart) < 0.02 else {
          fail("Released wall pressure retained movement", world: world)
          return .init()
        }
        if stageSeconds < 0.4 { return .init() }
        completed = 4
        mark("wall pressure released without stale movement")
        advance()
      case 5, 8:
        // Joystick forward is camera-relative: it presses into this wall and slides north.
        if stageSeconds < 1.5 { return .init(stick: [0, 1]) }
        movementStart = hero
        completed = stage + 1
        mark(
          stage == 5
            ? "camera-forward stick presses and slides along wall"
            : "repeated camera-forward stick presses and slides along wall")
        advance()
      case 6:
        guard simd_distance(hero, movementStart) < 0.02 else {
          fail("Released camera-forward input retained movement", world: world)
          return .init()
        }
        if stageSeconds < 0.4 { return .init() }
        completed = 7
        mark("camera-forward input released without stale movement")
        advance()
      case 7:
        if hero.y < -2 { return .init(stick: stick(towards: [-1, 1])) }
        completed = 8
        mark("run returns along wall before repeated camera-forward pressure")
        advance()
      case 9:
        if stageSeconds < 0.5 { return .init(stick: 0.45 * stick(towards: [-1, -1])) }
        completed = 10
        mark("walk slides north while pressing into wall")
        advance()
      case 10:
        if hero.y < -1.6 { return .init(stick: stick(towards: [-1, 1])) }
        completed = 11
        mark("run reverses south while pressing into wall")
        advance()
      case 11:
        if hero.y > -5.6 { return .init(stick: stick(towards: [-1, -1])) }
        completed = 12
        mark("run reverses north while pressing into wall")
        advance()
      case 12:
        if stageSeconds < 3 { return .init(stick: 0.45 * stick(towards: [-1, 1])) }
        completed = 13
        mark("walk slides south while pressing into wall")
        advance()
      default:
        if stageSeconds < 0.5 { return .init() }
        completed = 14
        mark("wall contact ends with a stable opaque exterior")
        finish(world)
      }
      return .init()
    }

    /// Retreat changes distance and risk, never the guard's identity or alert state.
    private func retreatInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("workshop guard alerted")
        advance()
      case 1:
        if var input = walk(world, through: [[3.2, 1.2], [5, 1.2], [5, -4]]) {
          input.keyboardSprint = true
          return input
        }
        completed = 2
        mark("hero rounds the exterior wall")
        advance()
      case 2:
        if let enemy = world.run.enemy, enemy.position.x > 2.3 + DuelArena.radius,
          enemy.position.y < -0.6
        {
          guard world.run.activeEncounter == 0 && world.run.clearedEncounters.isEmpty,
            enemy.health == DuelSimulation.enemyMaxHealth, !world.run.healingUsed
          else {
            fail("Exterior pursuit reset or cleared a living guard", world: world)
            return .init()
          }
          completed = 3
          mark("same guard pursues through door and around wall")
          advance()
        } else if stageSeconds > 15 {
          fail("The alerted guard could not follow the exterior route", world: world)
        }
      default:
        if seenWarnings.count == 2 {
          completed = 4
          mark("persistent outside pursuer retains both attacks")
          finish(world)
        } else if stageSeconds > 16 {
          fail("The outside guard did not retain both attacks", world: world)
        }
      }
      return .init(
        controllerFocus: !world.run.isFocused && frames.isMultiple(of: 2), keyboardGuard: true)
    }

    private func pursuitInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("live guard before open hall escape")
        advance()
      case 1:
        if var input = walk(world, through: [[-4, -1.8], [-8, -1.8], [-8, -3.5]]) {
          input.keyboardSprint = true
          return input
        }
        completed = 2
        mark("hero escapes into hall without clearing the guard")
        advance()
      case 2:
        if let enemy = world.run.enemies.first, enemy.fighter.position.x < -6.6 {
          completed = 3
          mark("same guard crosses hall doorway and continues pursuit")
          advance()
        } else if stageSeconds > 18 {
          fail("The guard never followed through the hall doorway", world: world)
        }
      case 3:
        if var input = walk(world, through: [[-9.5, -3.5], [-9.5, -1], [-4, -1], [-3, 1.2]]) {
          input.keyboardSprint = true
          return input
        }
        advance()
      default:
        if let enemy = world.run.enemies.first, enemy.fighter.position.x > -5.5,
          seenWarnings.count == 2
        {
          guard enemy.id == 0 && world.run.clearedEncounters.isEmpty && world.run.hero.health > 0
          else {
            fail("Room pursuit lost a living actor or awarded a clear", world: world)
            return .init()
          }
          completed = 4
          mark("both actors return through the doorway with encounter intact")
          finish(world)
        } else if stageSeconds > 20 {
          fail("The guard did not return through the doorway", world: world)
        }
      }
      return .init(
        controllerFocus: !world.run.isFocused && frames.isMultiple(of: 2), keyboardGuard: true)
    }

    private func pressureInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        advance()
      case 1:
        if let input = walk(
          world, through: [[-4, 1.2], [-4, -1.8], [-10.1, -1.8], [-12, -1.8]])
        {
          return input
        }
        guard Set(world.run.enemies.map(\.id)) == [0, 1] else {
          fail("Entering another room replaced the first alerted guard", world: world)
          return .init()
        }
        completed = 2
        mark("both room guards pursue together")
        advance()
      case 2:
        if let input = walk(
          world, through: [[-13.5, 0.8]])
        {
          return input
        }
        guard world.run.currentLevel == .ground, !world.run.isOnStairs else {
          fail("Multiple guards prevented the rear-room escape", world: world)
          return .init()
        }
        completed = 3
        mark("hero reaches rear room with both guards still alerted")
        roomPursuerIDs.removeAll()
        roomAttackIDs.removeAll()
        advance()
      case 3:
        if roomPursuerIDs == [0, 1], roomAttackIDs == [0, 1] {
          mark("both guards follow and independently attack")
          advance()
        } else if stageSeconds > 25 {
          fail("Both guards did not reach and threaten the rear room", world: world)
        }
        return .init(
          controllerFocus: !world.run.isFocused && frames.isMultiple(of: 2), keyboardGuard: true)
      case 4:
        if world.run.outcome == .lost {
          mark("careless stand against multiple enemies causes real defeat")
          advance()
          return .init(keyboardAction: true)
        } else if stageSeconds > 15 {
          fail("Overlapping enemies did not punish standing still", world: world)
        }
      default:
        guard stageSeconds > 0.15 else { return .init() }
        guard world.retries == 1, world.run.enemies.isEmpty,
          world.run.clearedEncounters.isEmpty, world.run.hero.health == 100,
          !world.run.suppliesRecovered, !world.run.healingUsed
        else {
          fail("Retry did not reset every pursuer and per-life find", world: world)
          return .init()
        }
        completed = 4
        mark("Retry resets both independent pursuers")
        finish(world)
      }
      return .init()
    }

    private func walk(_ world: GameWorld, through path: [SIMD2<Float>]) -> InputRules.Raw? {
      while waypoint < path.count {
        let offset = path[waypoint] - world.run.hero.position
        if simd_length(offset) < 0.13 {
          waypoint += 1
        } else {
          return .init(stick: stick(towards: offset))
        }
      }
      return nil
    }

    private func enterFirstRoom(_ world: GameWorld) -> InputRules.Raw? {
      if world.run.activeEncounter == 0, simd_distance(world.run.hero.position, [0, 1.2]) < 0.13 {
        return nil
      }
      return walk(world, through: [[5, 5.2], [3.2, 5.2], [3.2, 1.2], [0, 1.2]]) ?? .init()
    }

    private func combatInput(_ world: GameWorld) -> InputRules.Raw {
      let simulation = world.simulation
      guard let enemy = world.run.enemy else { return .init() }
      let offset = enemy.position - world.run.hero.position
      let distance = simd_length(offset)
      if !world.run.isFocused {
        if !simulation.canFocusEnemy, let id = world.run.activeEncounter {
          // A retreat may leave local Focus range; walk back instead of retrying an invalid toggle.
          retreating = false
          return .init(
            stick: stick(towards: DungeonLayout.encounters[id].home - world.run.hero.position))
        }
        return .init(controllerFocus: frames.isMultiple(of: 2))
      }
      if simulation.hero.stamina < 35 { retreating = true }
      if simulation.hero.stamina >= 80 { retreating = false }
      if retreating, enemy.action?.phase != .active, let id = world.run.activeEncounter {
        let home = DungeonLayout.encounters[id].home
        // Recover stamina inside the room instead of fleeing beyond the encounter's leash.
        return simd_distance(world.run.hero.position, home) < 4
          ? .init(stick: stick(towards: -offset)) : .init()
      }
      if let action = enemy.action {
        if action.phase == .active || (action.phase == .windup && action.phaseProgress > 0.55) {
          return .init(controllerGuard: true)
        }
        if action.phase == .recovery, action.duration - action.elapsed > 0.4,
          simulation.hero.action == nil, distance <= 2.1
        {
          return .init(controllerAttack: frames.isMultiple(of: 2))
        }
      }
      return distance > 1.8 ? .init(stick: stick(towards: offset)) : .init()
    }

    private func journeyInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("first room entered")
        advance()
      case 1:
        // A real injury proves the direct package route does not silently grant medicine.
        if world.simulation.hitsTaken == 0 { return .init() }
        if !world.run.clearedEncounters.contains(0) { return combatInput(world) }
        guard world.run.outcome == .fighting else {
          fail("Clearing the first room ended exploration", world: world)
          return .init()
        }
        completed = 2
        mark("first room cleared")
        advance()
      case 2:
        if world.run.activeEncounter == nil {
          return walk(world, through: [[-4, -1.8], [-8.5, -1.8], [-11.8, -1.8]]) ?? .init()
        }
        completed = 3
        mark("living room entered")
        advance()
      case 3:
        if !world.run.clearedEncounters.contains(1) { return combatInput(world) }
        completed = 4
        mark("living room cleared")
        advance()
      case 4:
        if let input = walk(
          world,
          through: [
            [-11.8, -1.8], [-12.5, 0.3],
            DungeonLayout.suppliesPosition,
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, !world.run.healingUsed,
          world.run.suppliesRecovered
        else {
          fail(
            "The rear room must recover supplies without granting optional medicine", world: world
          )
          return .init()
        }
        completed = 5
        mark("rear-room supplies recovered without optional medicine")
        advance()
      case 5:
        if let input = walk(
          world,
          through: [
            [-16.8, 0.3], [-16.8, -3],
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.shortcutOpen else {
          fail("Rear-room return or service shortcut did not open", world: world)
          return .init()
        }
        completed = 6
        mark("rear room returned and service door opened")
        advance()
      case 6:
        if let input = walk(
          world, through: [[-19, -3], [-20, 5], [5, 5], DungeonLayout.heroSpawn])
        {
          return input
        }
        completed = 7
        mark("outdoor shortcut returned to checkpoint")
        advance()
      default:
        if world.run.outcome != .won {
          return walk(world, through: [[6, 5], [6, -9.5], [-22.5, -9.5]]) ?? .init()
        }
        guard world.run.clearedEncounters.count == 2, !world.run.healingUsed,
          world.run.suppliesRecovered, world.run.shortcutOpen,
          levelsVisited == Set([0]), minimumElevation == 0, maximumElevation == 0
        else {
          fail("The direct supply mission did not finish without requiring medicine", world: world)
          return .init()
        }
        completed = 8
        mark("supplies brought to outdoor exit")
        finish(world)
      }
      return .init()
    }

    /// Choose hall recovery after a real injury, then use its optional quieter return route.
    private func recoveryDetourInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("workshop entered before recovery choice")
        advance()
      case 1:
        if world.simulation.hitsTaken == 0 { return .init() }
        if !world.run.clearedEncounters.contains(0) { return combatInput(world) }
        guard world.run.hero.health < DuelSimulation.heroMaxHealth, !world.run.healingUsed else {
          fail("The recovery detour needs a real unhealed injury", world: world)
          return .init()
        }
        completed = 2
        mark("real injury leaves a hall recovery choice")
        advance()
      case 2:
        if let input = walk(
          world,
          through: [
            [-4, -1.8], [-8, -1.8], DungeonLayout.healingPosition,
            DungeonLayout.shortcutControl,
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.healingUsed,
          world.run.hero.health == DuelSimulation.heroMaxHealth, !world.run.suppliesRecovered,
          world.run.shortcutOpen
        else {
          fail(
            "Hall medicine must heal and open the route without awarding rear-room supplies",
            world: world)
          return .init()
        }
        completed = 3
        mark("hall medicine heals and optional control opens rear route")
        advance()
      case 3:
        if let input = walk(
          world,
          through: [
            [-8, -1.8], [-4, -1.8], [0.8, 1.2], [3.2, 1.2], [3.2, 5.2],
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.clearedEncounters == [0] else {
          fail(
            "Recovery detour must return outside without requiring the second fight", world: world)
          return .init()
        }
        completed = 4
        mark("recovery route returns to courtyard before supplies")
        advance()
      case 4:
        if let input = walk(
          world,
          through: [
            [-20, 5.2], [-20, -3], [-17, -3], [-17, 0.3], DungeonLayout.suppliesPosition,
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.suppliesRecovered,
          world.run.hero.health == DuelSimulation.heroMaxHealth, world.run.healingUsed,
          world.run.clearedEncounters == [0], world.run.activeEncounter == nil
        else {
          fail(
            "The rear route must recover the package after optional hall healing",
            world: world)
          return .init()
        }
        completed = 5
        mark("rear route recovers rear-room package after optional healing")
        advance()
      case 5:
        if let input = walk(
          world,
          through: [
            [-17, 0.3], [-17, -3], [-20, -3],
          ])
        {
          return input
        }
        completed = 6
        mark("healed mission returns through service entrance")
        advance()
      default:
        if world.run.outcome != .won {
          return walk(world, through: [DungeonLayout.exitPosition]) ?? .init()
        }
        guard world.run.healingUsed, world.run.suppliesRecovered, world.run.shortcutOpen,
          world.run.clearedEncounters == [0], world.run.hero.health == DuelSimulation.heroMaxHealth,
          levelsVisited == Set([0]), minimumElevation == 0, maximumElevation == 0
        else {
          fail(
            "The hall recovery choice did not complete the single-floor route",
            world: world)
          return .init()
        }
        completed = 7
        mark("hall recovery detour completes mission without second fight")
        finish(world)
      }
      return .init()
    }

    /// Earn the optional hall shortcut, lose a real attempt, then use its quieter rear route.
    private func shortcutInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("workshop entered for optional detour")
        advance()
      case 1:
        if !world.run.clearedEncounters.contains(0) { return combatInput(world) }
        completed = 2
        mark("workshop cleared for hall access")
        advance()
      case 2:
        if let input = walk(
          world,
          through: [
            [-4, -1.8], [-8, -1.8], DungeonLayout.shortcutControl, [-8, -1.8],
          ])
        {
          return input
        }
        guard world.run.shortcutOpen, !world.run.suppliesRecovered,
          world.run.clearedEncounters == [0], world.run.visitedLevels == [.ground],
          world.run.currentLevel == .ground
        else {
          fail("The optional hall control did not open the rear entrance early", world: world)
          return .init()
        }
        completed = 3
        mark("hall control opens service entrance early")
        advance()
      case 3:
        if world.run.activeEncounter != 1 {
          return walk(world, through: [[-8.5, -1.8], [-11.8, -1.8]]) ?? .init()
        }
        advance()
      case 4:
        guard world.run.outcome == .lost else { return .init() }
        completed = 4
        mark("real combat death after earning shortcut")
        advance()
        return .init(keyboardAction: true)
      case 5:
        guard stageSeconds > 0.2, !world.controls.needsNeutralInput else { return .init() }
        guard world.retries == 1, world.run.shortcutOpen, !world.run.suppliesRecovered,
          !world.run.healingUsed, world.run.clearedEncounters.isEmpty,
          world.run.visitedLevels == [.ground], world.run.hero.health == 100,
          simd_distance(world.run.hero.position, DungeonLayout.heroSpawn) < 0.001
        else {
          fail("Death Retry did not retain only the earned shortcut", world: world)
          return .init()
        }
        completed = 5
        mark("death Retry retains shortcut and resets supplies")
        advance()
      case 6:
        guard world.run.activeEncounter == nil else {
          fail("The rear service route triggered a front-room encounter", world: world)
          return .init()
        }
        if let input = walk(
          world,
          through: [
            [5, 5], [-20, 5], [-20, -3], [-17, -3], [-17, 0.3], DungeonLayout.suppliesPosition,
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.suppliesRecovered,
          !world.run.healingUsed, world.run.hero.health == 100,
          world.run.clearedEncounters.isEmpty
        else {
          fail(
            "The shortcut did not reach supplies at full health without mandatory kills",
            world: world)
          return .init()
        }
        completed = 6
        mark("quiet rear route recovers supplies and leaves medical reserve")
        advance()
      case 7:
        if let input = walk(
          world,
          through: [
            [-17, 0.3], [-17, -3], [-20, -3],
          ])
        {
          return input
        }
        completed = 7
        mark("supplies returned through service entrance")
        advance()
      default:
        if world.run.outcome != .won {
          return walk(world, through: [[-22.5, -9.5]]) ?? .init()
        }
        guard world.run.suppliesRecovered, world.run.clearedEncounters.isEmpty,
          world.run.shortcutOpen, !world.run.healingUsed, world.run.hero.health == 100,
          world.retries == 1
        else {
          fail("The earned shortcut did not finish a quieter retried mission", world: world)
          return .init()
        }
        completed = 8
        mark("shortcut mission exits without mandatory combat")
        finish(world)
      }
      return .init()
    }

    private func defenceInput(_ world: GameWorld) -> InputRules.Raw {
      if stage == 0 {
        // Exercise an ordinary low-stick walk before the existing block/dodge route.
        // Full-stick travel selects Run, so it cannot validate the Walk capture.
        if seconds < 1.2 {
          return .init(stick: 0.45 * stick(towards: [5, 5.2] - world.run.hero.position))
        }
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("first room entered")
        advance()
      }
      if !world.run.isFocused { return .init(controllerFocus: frames.isMultiple(of: 2)) }
      guard world.run.hero.health == DuelSimulation.heroMaxHealth else {
        fail("The defence route took health damage", world: world)
        return .init()
      }
      if world.simulation.blocks == 0 { return .init(controllerGuard: true) }
      if stage == 1 {
        completed = 2
        mark("directional shield block")
        advance()
      }
      if world.simulation.evasions > 0, world.run.hero.action == nil {
        completed = 3
        mark("timed dodge contact")
        finish(world)
      }
      if let action = world.run.enemy?.action, action.phase == .windup,
        action.phaseProgress >= 0.9, stage == 2
      {
        advance()
        return .init(
          stick: stick(towards: world.simulation.enemy.position - world.run.hero.position),
          controllerDodge: true)
      }
      return .init()
    }

    private func focusInput(_ world: GameWorld) -> InputRules.Raw {
      if stage == 0 {
        if let input = enterFirstRoom(world) { return input }
        movementStart = world.run.hero.position
        frozenTime = world.simulation.elapsed
        advance()
        return .init(controllerFocus: true)
      }
      if stage == 1 {
        if world.simulation.elapsed == frozenTime && stageSeconds < 0.1 { return .init() }
        guard world.run.isFocused else {
          fail("Fresh Focus did not acquire the active guard", world: world)
          return .init()
        }
        completed = 1
        mark("active guard focused")
        advance()
      }
      if stage == 2 || stage == 3 {
        let towards = world.simulation.enemy.position - world.run.hero.position
        if stageSeconds < (stage == 2 ? 0.32 : 0.22) {
          return .init(stick: stick(towards: stage == 2 ? -towards : SIMD2(-towards.y, towards.x)))
        }
        guard world.run.isFocused,
          simd_distance(movementStart, world.run.hero.position) > 0.35,
          simd_dot(Movement.facing(yaw: world.run.hero.yaw), simd_normalize(towards)) > 0.95
        else {
          fail("Focused movement did not travel while retaining enemy facing", world: world)
          return .init()
        }
        completed += 1
        mark(stage == 2 ? "focused backpedal" : "focused strafe")
        movementStart = world.run.hero.position
        advance()
        return .init()
      }
      if stage == 4 {
        if !world.run.clearedEncounters.contains(0) { return combatInput(world) }
        guard !world.run.isFocused, world.run.outcome == .fighting else {
          fail("The cleared room retained Focus or ended the journey", world: world)
          return .init()
        }
        completed = 4
        movementStart = world.run.hero.position
        mark("guard cleared and focus released")
        advance()
      }
      if stage == 5 {
        if world.run.hero.action != nil {
          movementStart = world.run.hero.position
          stageSeconds = 0
          return .init()
        }
        if stageSeconds < 0.35 {
          return .init(stick: stick(towards: [-4, 0] - world.run.hero.position))
        }
        guard simd_distance(movementStart, world.run.hero.position) > 0.4 else {
          fail("Exploration did not continue after the fight", world: world)
          return .init()
        }
        completed = 5
        mark("exploration continues")
        finish(world)
      }
      return .init()
    }

    private func sprintInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        if movementStart == .zero { movementStart = world.run.hero.position }
        if stageSeconds < 0.5 { return .init(stick: stick(towards: [-1, 0])) }
        normalTravel = simd_distance(movementStart, world.run.hero.position)
        sprintStartStamina = world.run.hero.stamina
        movementStart = world.run.hero.position
        completed = 1
        mark("ordinary outdoor travel")
        advance()
      case 1:
        if stageSeconds < 0.5 {
          return .init(stick: stick(towards: [-1, 0]), keyboardSprint: true)
        }
        let travelled = simd_distance(movementStart, world.run.hero.position)
        guard travelled > normalTravel * 1.3,
          world.run.hero.stamina < sprintStartStamina - 5
        else {
          fail("Sprint did not travel faster with a real stamina cost", world: world)
          return .init()
        }
        completed = 2
        mark("faster sprint spends stamina")
        advance()
      case 2:
        if world.run.hero.stamina > 0 {
          let x = world.run.hero.position.x
          if x < -18 { retreating = true }
          if x > 6 { retreating = false }
          return .init(stick: stick(towards: [retreating ? 1 : -1, 0]), keyboardSprint: true)
        }
        completed = 3
        movementStart = world.run.hero.position
        mark("sprint exhausts actual stamina")
        advance()
        // Keep the same held input across this stage boundary; an artificial neutral
        // frame would release the exhaustion gate before we actually verify it.
        return .init(stick: stick(towards: [-1, 0]), keyboardSprint: true)
      case 3:
        guard !world.simulation.isSprinting else {
          fail("Held exhausted sprint restarted before release", world: world)
          return .init()
        }
        if stageSeconds < 0.5 {
          return .init(stick: stick(towards: [-1, 0]), keyboardSprint: true)
        }
        let distance = simd_distance(movementStart, world.run.hero.position)
        guard !world.simulation.isSprinting, distance > 0.8,
          distance < DuelSimulation.movementSpeed * stageSeconds * 1.1
        else {
          fail("Held sprint after exhaustion did not remain ordinary travel", world: world)
          return .init()
        }
        completed = 4
        mark("held exhausted sprint stays at ordinary speed")
        advance()
      default:
        if stageSeconds < 0.7 { return .init() }
        guard world.run.hero.stamina > 0, world.run.hero.health == 100,
          world.run.currentLevel == .ground
        else {
          fail("Released sprint did not recover safely outdoors", world: world)
          return .init()
        }
        completed = 5
        mark("released sprint recovers")
        finish(world)
      }
      return .init()
    }

    private func lungeInput(_ world: GameWorld) -> InputRules.Raw {
      if stage == 0 {
        if let input = enterFirstRoom(world) { return input }
        completed = 1
        mark("first room entered")
        advance()
      }
      if !world.run.isFocused { return .init(controllerFocus: frames.isMultiple(of: 2)) }
      guard let enemy = world.run.enemy else {
        fail("The lunge route lost its engaged opponent", world: world)
        return .init()
      }
      if stage == 1 {
        guard let action = enemy.action, action.kind == .thrust, action.phase == .windup,
          action.phaseProgress >= 0.45
        else { return .init(controllerGuard: true) }
        lungeOrigin = enemy.position
        lungeDirection = action.direction
        lungeHealth = world.run.hero.health
        lungeHits = world.simulation.hitsLanded
        movementStart = world.run.hero.position
        let side = SIMD2<Float>(-action.direction.y, action.direction.x)
        guard
          let clearSide = [side, -side].first(where: {
            world.simulation.hasClearPath(to: movementStart + $0 * 1.15)
          })
        else {
          fail("The lunge route has no legal sidestep", world: world)
          return .init()
        }
        sidestepDirection = clearSide
        completed = 2
        mark("committed thrust preparation")
        advance()
      }
      if stage == 2 {
        guard let action = enemy.action, action.kind == .thrust,
          action.direction == lungeDirection
        else {
          fail("The committed thrust changed direction or ended before inspection", world: world)
          return .init()
        }
        if action.phase != .recovery {
          return simd_distance(movementStart, world.run.hero.position) < 1.1
            ? .init(stick: stick(towards: sidestepDirection)) : .init()
        }
        let travel = simd_distance(lungeOrigin, enemy.position)
        guard world.run.hero.health == lungeHealth,
          simd_distance(movementStart, world.run.hero.position) >= 1.05,
          travel > 0.5 && travel <= action.lungeDistance + 0.001
        else {
          fail("Sidestepping did not avoid a real forward lunge", world: world)
          return .init()
        }
        completed = 3
        mark("sidestep avoids committed lunge")
        advance()
      }
      if world.simulation.hitsLanded > lungeHits {
        guard world.run.hero.health == lungeHealth else {
          fail("The lunge counter traded health instead of punishing the miss", world: world)
          return .init()
        }
        completed = 4
        mark("manual counter punishes recovery")
        finish(world)
        return .init()
      }
      guard let action = enemy.action, action.kind == .thrust, action.phase == .recovery else {
        fail("The missed lunge did not leave a usable manual counter window", world: world)
        return .init()
      }
      let offset = enemy.position - world.run.hero.position
      return simd_length(offset) > 1.8
        ? .init(stick: stick(towards: offset)) : .init(controllerAttack: frames.isMultiple(of: 2))
    }

    private func recoveryInput(_ world: GameWorld) -> InputRules.Raw {
      switch stage {
      case 0:
        guard world.simulation.elapsed > 0.6 else { return .init() }
        frozenTime = world.simulation.elapsed
        advance()
        return .init(keyboardPause: true)
      case 1:
        guard world.isPaused, abs(world.simulation.elapsed - frozenTime) < 0.0001 else {
          fail("Pause did not freeze the run", world: world)
          return .init()
        }
        if stageSeconds < 0.2 { return .init() }
        if stageSeconds < 0.6 {
          return .init(controllerAttack: true, controllerDodge: true, up: true)
        }
        completed = 1
        mark("paused inputs ignored")
        advance()
      case 2:
        guard stageSeconds > 0.2 else { return .init() }
        advance()
        return .init(keyboardPause: true)
      case 3:
        guard !world.isPaused, !world.controls.needsNeutralInput, stageSeconds > 0.25 else {
          return .init()
        }
        guard world.run.hero.action == nil else {
          fail("Paused combat replayed after Resume", world: world)
          return .init()
        }
        completed = 2
        movementStart = world.run.hero.position
        mark("released controls resume")
        advance()
      case 4:
        if stageSeconds < 0.3 { return .init(stick: stick(towards: [0, -1])) }
        guard simd_distance(movementStart, world.run.hero.position) > 0.4 else {
          fail("Fresh movement failed after Resume", world: world)
          return .init()
        }
        completed = 3
        mark("fresh movement")
        advance()
        return .init(keyboardPause: true)
      case 5:
        guard stageSeconds > 0.2 else { return .init() }
        advance()
        return .init(arrowDown: true)
      case 6:
        guard stageSeconds > 0.1 else { return .init() }
        advance()
        return .init(keyboardAction: true)
      default:
        guard stageSeconds > 0.15 else { return .init() }
        guard world.retries == 1, world.run.clearedEncounters.isEmpty,
          !world.run.shortcutOpen, !world.run.healingUsed, !world.run.suppliesRecovered,
          world.run.hero.health == DuelSimulation.heroMaxHealth,
          world.run.hero.action == nil,
          simd_distance(world.run.hero.position, DungeonLayout.heroSpawn) < 0.001
        else {
          fail("Restart did not restore the dungeon", world: world)
          return .init()
        }
        completed = 4
        mark("native menu restart")
        finish(world)
      }
      return .init()
    }

    func record(world: GameWorld, deltaTime: Float, milliseconds: Double) {
      guard !isFinished, deltaTime.isFinite, deltaTime > 0 else { return }
      if route == .cutaway && !sealedExteriorIsValid(world) { return }
      if route == .wallContact {
        guard world.run.currentLevel == .ground,
          !DungeonLayout.buildingBounds.contains(world.run.hero.position),
          world.run.activeEncounter == nil
        else {
          fail("Wall-contact route entered the house or activated an encounter", world: world)
          return
        }
        let data = WorldPresentationDefinition.shared.environment
        let eastWalls = data.wallTops.filter {
          $0.building && $0.exterior
            && $0.minimum[0] >= DungeonLayout.buildingBounds.maximum.x - 0.001
        }.map(\.node)
        guard !eastWalls.isEmpty else {
          fail("Wall-contact route has no exterior east-wall presentation", world: world)
          return
        }
        for name in eastWalls + [data.roof] {
          guard let entity = world.root.findEntity(named: name) else {
            fail("Wall-contact route cannot find \(name)", world: world)
            return
          }
          var ancestor: Entity? = entity
          while let current = ancestor {
            guard current.isEnabled, (current.components[OpacityComponent.self]?.opacity ?? 1) == 1
            else {
              fail("Exterior faded or disappeared during wall contact: \(name)", world: world)
              return
            }
            ancestor = current.parent
          }
        }
      }
      if world.sceneSpritesEnabled {
        guard world.visibleEnemySpritesValid && world.sentryResourceFamilyCount == 1 else {
          fail("Scene candidate exposed a live guard mesh or duplicated resources", world: world)
          return
        }
        sceneSpriteFrames += 1
      }
      frames += 1
      levelsVisited.insert(world.run.currentLevel.rawValue)
      minimumElevation = min(minimumElevation, world.run.heroElevation)
      maximumElevation = max(maximumElevation, world.run.heroElevation)
      if !world.environmentRoofVisible { roofHiddenFrames += 1 }
      if world.environmentCutWallCount > 0 { cutawayFrames += 1 }
      seconds += min(deltaTime, 0.2)
      stageSeconds += min(deltaTime, 0.2)
      frameTimes.append(Double(deltaTime) * 1_000)
      simulationTimes.append(milliseconds)
      let heroPresentation = world.heroPresentation
      let enemyPresentation = world.enemyPresentation
      heroClips.insert(heroPresentation.selectedClip)
      if heroPresentation.enabled { heroEnabledFrames += 1 }
      if enemyPresentation.enabled { enemyClips.insert(enemyPresentation.selectedClip) }
      if !world.isPaused, !world.controls.needsNeutralInput {
        if let previousHeroPoseRevision {
          if previousHeroPoseRevision == heroPresentation.basePoseRevision {
            heldBasePoseFrames += 1
          } else {
            changedBasePoseFrames += 1
          }
        }
        previousHeroPoseRevision = heroPresentation.basePoseRevision
      }
      for presentation in [heroPresentation] + world.enemyPresentations.map(\.presentation)
      where presentation.enabled {
        maximumRightGripGap = max(maximumRightGripGap, presentation.rightGripGap)
        maximumLeftGripGap = max(maximumLeftGripGap, presentation.leftGripGap)
      }
      maximumActiveEnemies = max(maximumActiveEnemies, world.run.enemies.count)
      attackingEnemyIDs.formUnion(world.simulation.opponentAttackCounts.keys)
      // Only arrival and active attacks after the actual escape count as pursuit evidence.
      // The rear guard's home is already in this room; spawning or attacking there is not enough.
      if route == .pressure, stage == 3 {
        for opponent in world.run.enemies {
          let fighter = opponent.fighter
          if fighter.location == world.run.hero.location,
            simd_distance(fighter.position, world.run.hero.position) <= 2.4
          {
            roomPursuerIDs.insert(opponent.id)
            if fighter.action?.phase == .active { roomAttackIDs.insert(opponent.id) }
          }
        }
      }
      let visibleIDs = Set(world.enemyPresentations.filter { $0.presentation.enabled }.map(\.id))
      if !sawLandingThreat, world.run.isOnStairs,
        world.run.enemies.contains(where: {
          $0.fighter.location.stair == nil
            && $0.fighter.location.level != world.run.visibilityLevel
            && world.run.hero.location.connectedLevels.contains($0.fighter.location.level)
            && visibleIDs.contains($0.id)
        })
      {
        sawLandingThreat = true
        mark("adjacent landing threat remains visible")
      }
      previousEnemyActions = previousEnemyActions.filter { visibleIDs.contains($0.key) }
      warnedEnemies.formIntersection(visibleIDs)
      for opponent in world.run.enemies where visibleIDs.contains(opponent.id) {
        let id = opponent.id
        if let action = opponent.fighter.action, action.phase == .windup {
          let previous = previousEnemyActions[id]
          if previous?.phase != .windup || previous?.kind != action.kind
            || action.elapsed < (previous?.elapsed ?? .infinity)
          {
            windupsObserved += 1
            warnedEnemies.remove(id)
          }
          let kind = action.kind == .thrust ? "thrust" : "sweep"
          if !world.isPaused, !world.controls.needsNeutralInput, world.warningIDs.contains(id) {
            if warnedEnemies.insert(id).inserted { windupsWarned += 1 }
            if seenWarnings.insert(kind).inserted { mark("\(kind) warning visible") }
          }
          if action.phaseProgress > 0.2, seenThreats.insert("\(kind) wind-up").inserted {
            mark("\(kind) wind-up")
          }
        }
        previousEnemyActions[id] = opponent.fighter.action
      }
      let action = world.run.enemy?.action
      let warningVisible = world.run.activeEncounter.map { world.warningIDs.contains($0) } ?? false
      if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
        orientation =
          switch scene.effectiveGeometry.interfaceOrientation {
          case .landscapeLeft: "landscapeLeft"
          case .landscapeRight: "landscapeRight"
          default: "unknown"
          }
      }
      if let folder {
        do { try world.recordSpriteTrace(folder: folder, seconds: seconds) } catch {
          fail("Could not write actual sprite evidence: \(error)", world: world)
          return
        }
        for opponent in world.run.enemies {
          let fighter = opponent.fighter
          let action = fighter.action
          append(
            "\(seconds),\(opponent.id),\(fighter.position.x),\(fighter.position.y),"
              + "\(fighter.location.elevation(at: fighter.position)),\(fighter.location.level.rawValue),"
              + "\(fighter.location.stair ?? -1),\(fighter.health),"
              + "\(action.map { String(describing: $0.kind) } ?? "none"),"
              + "\(action.map { String(describing: $0.phase) } ?? "none"),\(action?.elapsed ?? 0),"
              + "\(visibleIDs.contains(opponent.id)),\(world.warningIDs.contains(opponent.id))\n",
            to: folder.appendingPathComponent("opponents.csv"))
        }
        let hero = world.run.hero
        let enemy = world.simulation.enemy
        let kind = action.map { String(describing: $0.kind) } ?? "none"
        let phase = action.map { String(describing: $0.phase) } ?? "none"
        let cutHeight = world.cutawayLevels["house"].map { String($0) } ?? "full"
        append(
          "\(seconds),\(hero.position.x),\(hero.position.y),\(enemy.position.x),\(enemy.position.y),"
            + "\(hero.health),\(enemy.health),\(hero.stamina),\(world.session.mode),\(world.run.isFocused),\(hero.yaw),"
            + "\(world.run.activeEncounter ?? -1),\(world.run.clearedEncounters.count),\(world.run.shortcutOpen),\(world.run.healingUsed),\(world.run.suppliesRecovered),"
            + "\(kind),\(phase),\(warningVisible),\(world.warningTriangleCount),"
            + "\(world.run.currentLevel.rawValue),\(world.run.heroElevation),\(world.environmentRoofVisible),"
            + "\(world.environmentCutWallCount),\(world.simulation.isSprinting),"
            + "\(heroPresentation.style.rawValue),"
            + "\(presentationTrace(heroPresentation)),\(presentationTrace(enemyPresentation)),"
            + "\(world.interiorVisible),\(cutHeight)\n",
          to: folder.appendingPathComponent("trace.csv"))
      }
      if seconds > 180 { fail("Scenario exceeded its 180-second budget", world: world) }
    }

    private func advance() {
      stage += 1
      stageSeconds = 0
      waypoint = 0
    }

    private func mark(_ name: String) {
      marks.append(Mark(name: name, time: seconds))
      if let folder {
        append(
          "\(seconds)\t\(orientation)\t\(name)\n", to: folder.appendingPathComponent("marks.log"))
      }
    }

    private func fail(_ reason: String, world: GameWorld) {
      failures.append(reason)
      finish(world)
    }

    private func finish(_ world: GameWorld) {
      guard !isFinished else { return }
      if windupsWarned != windupsObserved {
        failures.append(
          "Only \(windupsWarned) of \(windupsObserved) observed wind-ups showed a cue")
      }
      let simulation = world.simulation
      let outcome =
        switch world.run.outcome {
        case .fighting: "fighting"
        case .won: "won"
        case .lost: "lost"
        }
      summary = Summary(
        scenario: name, passed: failures.isEmpty && completed == steps,
        seconds: seconds, stepsCompleted: completed, steps: steps, frames: frames,
        failures: failures, frameMilliseconds: Metrics(frameTimes),
        simulationMilliseconds: Metrics(simulationTimes),
        outcome: outcome, heroHealth: world.run.hero.health, enemyHealth: simulation.enemy.health,
        stamina: world.run.hero.stamina, heroHits: simulation.hitsLanded, blocks: simulation.blocks,
        evasions: simulation.evasions, retries: world.retries, focused: world.run.isFocused,
        cameraPitch: WorldCamera.pitchDegrees,
        cameraOffset: [WorldCamera.offset.x, WorldCamera.offset.y, WorldCamera.offset.z],
        cameraProjection: WorldCamera.projectionKind,
        orthographicHeight: WorldCamera.orthographicHeight,
        warningsShown: seenWarnings.sorted(),
        windupsObserved: windupsObserved, windupsWarned: windupsWarned,
        encountersCleared: world.run.clearedEncounters.sorted(),
        shortcutOpen: world.run.shortcutOpen, healingUsed: world.run.healingUsed,
        suppliesRecovered: world.run.suppliesRecovered, marks: marks,
        levelsVisited: levelsVisited.sorted(), minimumElevation: minimumElevation,
        maximumElevation: maximumElevation, roofHiddenFrames: roofHiddenFrames,
        cutawayFrames: cutawayFrames, visualStyle: world.heroPresentation.style.rawValue,
        renderer: world.sceneSpritesEnabled ? "scene-sprites" : "unprepared",
        sceneSpriteFrames: sceneSpriteFrames,
        houseSpritePieces: world.sceneSpritePieceCount,
        sceneSpriteRGBABytes: world.sceneSpriteRGBABytes,
        sentryResourceFamilies: world.sentryResourceFamilyCount,
        gripMeasurement: world.spritePresentation == nil
          ? "unprepared" : "hidden-3D-reference-only",
        heroClips: heroClips.sorted(), enemyClips: enemyClips.sorted(),
        heldBasePoseFrames: heldBasePoseFrames, changedBasePoseFrames: changedBasePoseFrames,
        maximumRightGripGap: maximumRightGripGap, maximumLeftGripGap: maximumLeftGripGap,
        heroEnabledFrames: heroEnabledFrames,
        naturalGripGatePassed: maximumRightGripGap <= 0.001 && maximumLeftGripGap <= 0.001,
        maximumActiveEnemies: maximumActiveEnemies, attackingEnemyIDs: attackingEnemyIDs.sorted(),
        roomPursuerIDs: roomPursuerIDs.sorted(), roomAttackIDs: roomAttackIDs.sorted())
      if let folder, let summary {
        do {
          try JSONEncoder().encode(summary).write(
            to: folder.appendingPathComponent("summary.json"), options: .atomic)
        } catch { failures.append("Could not write final playtest evidence") }
      }
    }

    private func append(_ line: String, to path: URL) {
      guard let data = line.data(using: .utf8), let handle = try? FileHandle(forWritingTo: path)
      else { return }
      defer { try? handle.close() }
      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: data)
    }

    private func presentationTrace(_ value: MannequinPresentation) -> String {
      "\(value.drawnYaw),\(value.bodyYaw),\(value.weaponYaw),\(value.selectedClip),"
        + "\(value.sampledPoseTime),\(value.basePoseRevision),\(value.rightGripGap),"
        + "\(value.leftGripGap),\(value.enabled)"
    }
  }
#endif
