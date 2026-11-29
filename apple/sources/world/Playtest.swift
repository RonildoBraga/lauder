#if DEBUG
  import Foundation
  import UIKit
  import simd

  /// Native command routes through the actual dungeon; never inject damage, poses or progress.
  @MainActor
  final class PlaytestRunner {
    enum Route: Sendable {
      case journey, defence, recovery, focus, sprint, lunge, shortcut, retreat
    }
    private nonisolated static let journey = Route.journey
    private nonisolated static let defence = Route.defence
    private nonisolated static let recovery = Route.recovery
    private nonisolated static let focus = Route.focus
    private nonisolated static let sprint = Route.sprint
    private nonisolated static let lunge = Route.lunge
    private nonisolated static let shortcut = Route.shortcut
    private nonisolated static let retreat = Route.retreat
    nonisolated static let scenarios: [(String, Route)] = [
      ("outdoor-journey", journey),
      ("outdoor-defence", defence),
      ("outdoor-recovery", recovery),
      ("outdoor-focus", focus),
      ("outdoor-sprint", sprint),
      ("outdoor-lunge", lunge),
      ("outdoor-shortcut", shortcut),
      ("outdoor-retreat", retreat),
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
      let heroClips: [String]
      let enemyClips: [String]
      let heldBasePoseFrames: Int
      let changedBasePoseFrames: Int
      let maximumRightGripGap: Float
      let maximumLeftGripGap: Float
      let heroEnabledFrames: Int
      let naturalGripGatePassed: Bool
    }

    let name: String
    let route: Route
    private(set) var summary: Summary?
    private(set) var frames = 0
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
    private var previousEnemyAction: DuelAction?
    private var previousEncounter: Int?
    private var windupsObserved = 0
    private var windupsWarned = 0
    private var currentWindupWarned = false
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
      case .retreat: 5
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
              "seconds,heroX,heroZ,enemyX,enemyZ,heroHealth,enemyHealth,stamina,mode,focused,heroYaw,encounter,cleared,shortcut,healing,supplies,enemyAction,enemyPhase,warningVisible,warningTriangles,level,elevation,roofVisible,cutWalls,sprinting,visualStyle,heroDrawnYaw,heroBodyYaw,heroWeaponYaw,heroClip,heroPoseTime,heroPoseRevision,heroRightGripGap,heroLeftGripGap,heroEnabled,enemyDrawnYaw,enemyBodyYaw,enemyWeaponYaw,enemyClip,enemyPoseTime,enemyPoseRevision,enemyRightGripGap,enemyLeftGripGap,enemyEnabled\n"
              .write(
                to: folder.appendingPathComponent("trace.csv"), atomically: true, encoding: .utf8)
            try "".write(
              to: folder.appendingPathComponent("marks.log"), atomically: true, encoding: .utf8)
          } catch {
            failures.append("Could not prepare playtest evidence: \(error.localizedDescription)")
          }
        }
      }
    }

    func input(world: GameWorld) -> InputRules.Raw {
      guard !isFinished else { return .init() }
      if frames < 3 { return .init() }
      if world.run.outcome == .lost && !(route == .shortcut && stage == 4) {
        fail("The route lost its only attempt", world: world)
        return .init()
      }
      switch route {
      case .journey: return journeyInput(world)
      case .defence: return defenceInput(world)
      case .recovery: return recoveryInput(world)
      case .focus: return focusInput(world)
      case .sprint: return sprintInput(world)
      case .lunge: return lungeInput(world)
      case .shortcut: return shortcutInput(world)
      case .retreat: return retreatInput(world)
      }
    }

    private func stick(towards direction: SIMD2<Float>) -> SIMD2<Float> {
      Movement.stick(towards: direction, cameraOffset: WorldCamera.offset)
    }

    /// Draw a real committed thrust through the entrance, then retreat around its solid wall.
    private func retreatInput(_ world: GameWorld) -> InputRules.Raw {
      let enemy = world.run.enemy
      switch stage {
      case 0:
        if let input = walk(world, through: [[5, 0.75], [1.5, 0.75]]) {
          return input
        }
        guard world.run.activeEncounter == 0 else {
          fail("The doorway route did not activate the workshop guard", world: world)
          return .init()
        }
        completed = 1
        mark("live guard lured to east entrance")
        advance()
      case 1:
        if !world.run.isFocused {
          return .init(controllerFocus: frames.isMultiple(of: 2), keyboardGuard: true)
        }
        if var input = walk(world, through: [[2.7, 0.75]]) {
          input.keyboardGuard = true
          return input
        }
        advance()
      case 2:
        if let enemy, enemy.action?.kind == .thrust, enemy.action?.phase == .windup {
          lungeOrigin = enemy.position
          mark("committed thrust drawn through doorway")
          advance()
        } else if stageSeconds > 12 {
          fail("The entrance guard did not commit a thrust", world: world)
        } else {
          return .init(
            controllerFocus: !world.run.isFocused && frames.isMultiple(of: 2),
            keyboardGuard: true)
        }
      case 3:
        if let input = walk(world, through: [[4.2, -1.2]]) { return input }
        advance()
      case 4:
        if enemy?.action?.kind == .thrust, enemy?.action?.phase == .recovery {
          advance()
        } else if stageSeconds > 4 {
          fail("The committed doorway thrust never reached recovery", world: world)
        }
      case 5:
        if let input = walk(world, through: [[3, -3.4]]) { return input }
        advance()
      case 6:
        if let enemy, enemy.position.y < -0.9 {
          guard enemy.position.x > 2.3 + DuelArena.radius,
            simd_distance(enemy.position, lungeOrigin) > 1
          else {
            fail("The guard never actually travelled outside the wall", world: world)
            return .init()
          }
          completed = 2
          mark("guard outside and south of entrance")
          advance()
        } else if stageSeconds > 12 {
          fail("The guard did not follow around the exterior corner", world: world)
        } else {
          return .init(
            controllerFocus: !world.run.isFocused && frames.isMultiple(of: 2),
            keyboardGuard: true)
        }
      case 7:
        if var input = walk(world, through: [[8, -3]]) {
          input.keyboardSprint = true
          return input
        }
        lungeHealth = world.run.hero.health
        completed = 3
        mark("hero retreats beyond local leash")
        advance()
      case 8:
        if world.run.activeEncounter == nil {
          guard world.run.clearedEncounters.isEmpty, world.simulation.hitsLanded == 0,
            simd_distance(world.simulation.enemy.position, DungeonLayout.encounters[0].home) < 0.15,
            world.run.hero.health <= lungeHealth, !world.run.healingUsed
          else {
            fail(
              "Retreat cleared the guard, healed the hero or skipped its real return", world: world)
            return .init()
          }
          lungeHealth = world.run.hero.health
          completed = 4
          mark("guard returns through doorway and disengages")
          advance()
        } else if stageSeconds > 20 {
          fail("The leashed guard remained stuck outside the wall", world: world)
        }
      default:
        if let input = walk(world, through: [[3.2, -3], [3.2, 1.2], [0, 1.2]]) { return input }
        guard world.run.activeEncounter == 0,
          world.run.enemy?.health == DuelSimulation.enemyMaxHealth,
          world.run.hero.health == lungeHealth, world.run.clearedEncounters.isEmpty
        else {
          fail("Re-entry did not create a fresh guard while preserving hero health", world: world)
          return .init()
        }
        completed = 5
        mark("re-entry starts fresh guard without healing hero")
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
        // A real native injury makes the optional recovery find meaningful; no injected health.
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
            [-11.8, -1.8], [-12.5, 0.3], [-15, 0.3], [-15, -5.65], [-12.5, -5.65],
            [-12.5, -4],
          ])
        {
          return input
        }
        guard world.run.currentLevel == .cellar, world.run.healingUsed,
          world.run.suppliesRecovered
        else {
          fail("The cellar did not recover supplies and heal the real injury", world: world)
          return .init()
        }
        completed = 5
        mark("cellar supplies recovered and injury healed")
        advance()
      case 5:
        if let input = walk(
          world,
          through: [
            [-12.5, -5.65], [-15, -5.65], [-15, 0.3], [-15, 0.8], [-16.8, 0.8], [-16.8, -3],
          ])
        {
          return input
        }
        guard world.run.currentLevel == .ground, world.run.shortcutOpen else {
          fail("Cellar return or service shortcut did not open", world: world)
          return .init()
        }
        completed = 6
        mark("cellar returned and service door opened")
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
        guard world.run.clearedEncounters.count == 2, world.run.healingUsed,
          world.run.suppliesRecovered, world.run.shortcutOpen,
          levelsVisited == Set([-1, 0]), minimumElevation <= -2.99
        else {
          fail("The direct supply mission did not finish without requiring upstairs", world: world)
          return .init()
        }
        completed = 8
        mark("supplies brought to outdoor exit")
        finish(world)
      }
      return .init()
    }

    /// Earn the optional upstairs shortcut, lose a real attempt, then use its quieter rear route.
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
        mark("workshop cleared for upstairs access")
        advance()
      case 2:
        if let input = walk(
          world,
          through: [
            [-4, -1.8], [0.8, 0.1], [0.8, -4.55], [-3.5, -4.55], [-3.5, -1.5],
            [-3.5, -4.55], [0.8, -4.55], [0.8, 0.1], [-4, 0.1], [-4, -1.8],
          ])
        {
          return input
        }
        guard world.run.shortcutOpen, !world.run.suppliesRecovered,
          world.run.clearedEncounters == [0], world.run.visitedLevels.contains(.upper),
          world.run.currentLevel == .ground
        else {
          fail("The optional upstairs control did not open the rear entrance early", world: world)
          return .init()
        }
        completed = 3
        mark("upstairs control opens service entrance early")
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
            [5, 5], [-20, 5], [-20, -3], [-17, -3], [-17, 0.8], [-15, 0.8], [-15, 0.3],
            [-15, -5.65], [-12.5, -5.65], [-12.5, -4],
          ])
        {
          return input
        }
        guard world.run.currentLevel == .cellar, world.run.suppliesRecovered,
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
            [-12.5, -5.65], [-15, -5.65], [-15, 0.3], [-15, 0.8], [-17, 0.8], [-17, -3], [-20, -3],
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
      if world.simulation.evasions > 0 {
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
      for presentation in [heroPresentation, enemyPresentation] where presentation.enabled {
        maximumRightGripGap = max(maximumRightGripGap, presentation.rightGripGap)
        maximumLeftGripGap = max(maximumLeftGripGap, presentation.leftGripGap)
      }
      let action = world.run.enemy?.action
      let warningVisible =
        world.root.findEntity(named: "duel.attack-warning")?.isEnabled == true
        && world.warningTriangleCount > 0
      if let action, action.phase == .windup {
        if previousEncounter != world.run.activeEncounter
          || previousEnemyAction?.kind != action.kind
          || action.elapsed < (previousEnemyAction?.elapsed ?? .infinity)
        {
          windupsObserved += 1
          currentWindupWarned = false
        }
        let kind = action.kind == .thrust ? "thrust" : "sweep"
        if !world.isPaused, !world.controls.needsNeutralInput, warningVisible {
          if !currentWindupWarned {
            windupsWarned += 1
            currentWindupWarned = true
          }
          if seenWarnings.insert(kind).inserted { mark("\(kind) warning visible") }
        }
        if action.phaseProgress > 0.2, seenThreats.insert("\(kind) wind-up").inserted {
          mark("\(kind) wind-up")
        }
      }
      previousEnemyAction = action
      previousEncounter = world.run.activeEncounter
      if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
        orientation =
          switch scene.effectiveGeometry.interfaceOrientation {
          case .landscapeLeft: "landscapeLeft"
          case .landscapeRight: "landscapeRight"
          default: "unknown"
          }
      }
      if let folder {
        let hero = world.run.hero
        let enemy = world.simulation.enemy
        let kind = action.map { String(describing: $0.kind) } ?? "none"
        let phase = action.map { String(describing: $0.phase) } ?? "none"
        append(
          "\(seconds),\(hero.position.x),\(hero.position.y),\(enemy.position.x),\(enemy.position.y),"
            + "\(hero.health),\(enemy.health),\(hero.stamina),\(world.session.mode),\(world.run.isFocused),\(hero.yaw),"
            + "\(world.run.activeEncounter ?? -1),\(world.run.clearedEncounters.count),\(world.run.shortcutOpen),\(world.run.healingUsed),\(world.run.suppliesRecovered),"
            + "\(kind),\(phase),\(warningVisible),\(world.warningTriangleCount),"
            + "\(world.run.currentLevel.rawValue),\(world.run.heroElevation),\(world.environmentRoofVisible),"
            + "\(world.environmentCutWallCount),\(world.simulation.isSprinting),"
            + "\(heroPresentation.style.rawValue),"
            + "\(presentationTrace(heroPresentation)),\(presentationTrace(enemyPresentation))\n",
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
        heroClips: heroClips.sorted(), enemyClips: enemyClips.sorted(),
        heldBasePoseFrames: heldBasePoseFrames, changedBasePoseFrames: changedBasePoseFrames,
        maximumRightGripGap: maximumRightGripGap, maximumLeftGripGap: maximumLeftGripGap,
        heroEnabledFrames: heroEnabledFrames,
        naturalGripGatePassed: maximumRightGripGap <= 0.001 && maximumLeftGripGap <= 0.001)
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
