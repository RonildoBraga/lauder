import Testing
import simd

@testable import Lauder

struct DuelNavigationTests {
  @Test(arguments: DungeonLayout.stairs, [Float(20), 30, 59, 120])
  func landingApproachesDoNotMutuallyStopTwoSeparatedGuards(
    stair: DungeonLayout.Stair, frameRate: Float
  ) {
    let space = DuelSpace.house(shortcutOpen: false)
    for fromEnd in [true, false] {
      let level = fromEnd ? stair.from : stair.to
      let endpoint = fromEnd ? stair.start : stair.end
      let inward = fromEnd ? stair.direction : -stair.direction
      let side = SIMD2<Float>(-inward.y, inward.x)
      let outside: Float = level == .upper ? 0.5 : 0.8
      let first = endpoint - inward * outside + side * 0.45
      let second = endpoint - inward * outside - side * 0.45
      for twoGuards in [false, true] {
        var duel = DuelSimulation(
          heroPosition: endpoint + inward * 1.8, enemyPosition: first,
          heroLocation: DuelLocation(level: level, stair: stair.id),
          enemyLocation: DuelLocation(level: level), enemyHome: first,
          enemyEnabled: true, endsOnEnemyDefeat: false)
        duel.useHouse(shortcutOpen: false)
        if twoGuards {
          duel.beginEncounter(at: second, leash: 20, firstAttack: .thrust, id: 1, level: level)
        }
        #expect(space.collision(at: DuelLocation(level: level)).canTraverse(from: first, to: first))
        #expect(
          space.collision(at: DuelLocation(level: level)).canTraverse(from: second, to: second))
        var entered: Set<Int> = []
        for _ in 0..<Int(frameRate * 6) where duel.outcome == .fighting {
          duel.step(
            .init(guardHeld: true, focusPressed: duel.canFocusEnemy && !duel.isFocused),
            deltaTime: 1 / frameRate)
          expectActorClearance(duel, space: space)
          entered.formUnion(
            duel.opponents.filter { $0.fighter.location.stair == stair.id }.map(\.id))
          if !entered.isEmpty, !duel.opponentAttackCounts.isEmpty { break }
        }
        #expect(
          !entered.isEmpty && !duel.opponentAttackCounts.isEmpty,
          "a clear landing must lead to engagement, not mutual idle convergence")
      }
    }
  }

  @Test(arguments: DungeonLayout.stairs)
  func shiftedPortalApproachesStayClearAndInsideTheActualEntryWindow(stair: DungeonLayout.Stair)
    throws
  {
    let space = DuelSpace.house(shortcutOpen: false)
    for fromEnd in [true, false] {
      let level = fromEnd ? stair.from : stair.to
      let endpoint = fromEnd ? stair.start : stair.end
      let inward = fromEnd ? stair.direction : -stair.direction
      let side = SIMD2<Float>(-inward.y, inward.x)
      let outside: Float = level == .upper ? 0.5 : 0.8
      var target = fighter(endpoint + inward * 1.8, level: level)
      target.location.stair = stair.id
      for offset: Float in [-0.7, 0.7] {
        let actor = fighter(endpoint - inward * outside + side * offset, level: level)
        let waypoint = try #require(space.waypoint(from: actor, to: target))
        #expect(space.collision(at: actor.location).canTraverse(from: actor.position, to: waypoint))
        #expect(stair.entry(from: level, at: waypoint, movement: inward))
      }
    }
  }

  @Test func aRealRampBodyQueueStaysSolidAndResumesWhenTheHeroMovesThenReverses() throws {
    let space = DuelSpace.house(shortcutOpen: false)
    let stair = DungeonLayout.stairs[0]
    var duel = DuelSimulation(
      heroPosition: [0.77, -1.44], enemyPosition: [0.8, -0.65], heroYaw: .pi,
      heroLocation: DuelLocation(stair: 0), enemyLocation: DuelLocation(stair: 0),
      enemyHome: [0.8, -0.65], endsOnEnemyDefeat: false)
    duel.useHouse(shortcutOpen: false)
    duel.beginEncounter(at: [0.31, 0.01], leash: 20, firstAttack: .thrust, id: 1)
    for _ in 0..<360 {
      duel.step(
        .init(guardHeld: true, focusPressed: duel.canFocusEnemy && !duel.isFocused),
        deltaTime: DuelSimulation.fixedStep)
      expectActorClearance(duel, space: space)
    }
    let leading = try #require(duel.opponents.first { $0.id == 0 }).fighter
    let queued = try #require(duel.opponents.first { $0.id == 1 }).fighter
    #expect(duel.opponentAttackCounts[0] != nil && duel.opponentAttackCounts[1] == nil)
    #expect(stair.progress(at: queued.position) < stair.progress(at: leading.position))
    #expect(!space.canContact(from: queued, to: duel.hero))
    for direction in [stair.direction, -stair.direction] {
      for _ in 0..<240 where duel.outcome == .fighting {
        duel.step(
          .init(
            movement: direction, guardHeld: true,
            focusPressed: duel.canFocusEnemy && !duel.isFocused),
          deltaTime: DuelSimulation.fixedStep)
        expectActorClearance(duel, space: space)
      }
    }
    let resumed = try #require(duel.opponents.first { $0.id == 1 }).fighter
    #expect(resumed.location.stair == 0)
    #expect(stair.progress(at: resumed.position) > stair.progress(at: queued.position) + 0.15)
  }

  private func expectActorClearance(_ duel: DuelSimulation, space: DuelSpace) {
    let actors = [duel.hero] + duel.opponents.map(\.fighter)
    for first in actors.indices {
      for second in actors.indices where second > first {
        let a = actors[first]
        let b = actors[second]
        if space.sameSurface(a.location, at: a.position, b.location, at: b.position) {
          #expect(
            simd_distance(a.position, b.position) >= DuelArena.radius * 2 + PartyMotion.skin
              - 0.0001)
        }
      }
    }
  }

  @Test(arguments: DungeonLayout.stairs)
  func occupiedRampsKeepBothLandingThreatsVisibleThroughoutEitherDirection(
    stair: DungeonLayout.Stair
  ) {
    for source in [stair.from, stair.to] {
      let occupied = DuelLocation(level: source, stair: stair.id)
      #expect(occupied.connectedLevels == [stair.from, stair.to])
      for unrelated in DungeonLayout.Level.allCases
      where unrelated != stair.from && unrelated != stair.to {
        #expect(!occupied.connectedLevels.contains(unrelated))
      }
    }
    for floor in DungeonLayout.Level.allCases {
      #expect(DuelLocation(level: floor).connectedLevels == [floor])
    }
    let space = DuelSpace.house(shortcutOpen: false)
    let source = stair.to
    var hero = fighter(stair.end - stair.direction * 0.7, level: source)
    hero.location.stair = stair.id
    let guardAtLanding = fighter(stair.end + stair.direction * 0.5, level: source)
    #expect(space.canContact(from: guardAtLanding, to: hero))
    #expect(hero.location.connectedLevels.contains(guardAtLanding.location.level))
    // A longer reversal may leave current hit reach while the accepted thrust is still owed.
    hero.position -= stair.direction * 0.8
    #expect(hero.location.connectedLevels.contains(guardAtLanding.location.level))
  }

  @Test(arguments: DungeonLayout.stairs)
  func rampsAreContinuouslyTraversableInBothDirections(stair: DungeonLayout.Stair) {
    let space = DuelSpace.house(shortcutOpen: false)
    var location = DuelLocation(level: stair.from)
    var position = stair.start - stair.direction * 0.6
    for forward in [true, false] {
      let destination = forward ? stair.to : stair.from
      let direction = forward ? stair.direction : -stair.direction
      var previous = location.elevation(at: position)
      var entered = false
      for _ in 0..<900 {
        position = space.move(from: position, location: &location, delta: direction * 2.8 / 120)
        entered = entered || location.stair != nil
        let height = location.elevation(at: position)
        #expect(abs(height - previous) < 0.03)
        previous = height
        if location.level == destination && location.stair == nil { break }
      }
      #expect(entered && location.level == destination && location.stair == nil)
      #expect(location.elevation(at: position) == DungeonLayout.level(destination).elevation)
    }
  }

  @Test func aRampCanStopReverseAndRejectSidewaysFalls() {
    let space = DuelSpace.house(shortcutOpen: false)
    var location = DuelLocation(stair: 0)
    var point = SIMD2<Float>(0.8, -2)
    let height = location.elevation(at: point)
    #expect(space.move(from: point, location: &location, delta: .zero) == point)
    point = space.move(from: point, location: &location, delta: [0.1, 0])
    #expect(point == SIMD2<Float>(0.8, -2) && location.elevation(at: point) == height)
    for _ in 0..<400 {
      point = space.move(from: point, location: &location, delta: [0, 2.8 / 120])
      if location.stair == nil { break }
    }
    #expect(location.level == .ground && location.stair == nil)
  }

  @Test(arguments: [false, true])
  func navigationUsesRealDoorwaysAndBothRampsWithoutTeleporting(shortcutOpen: Bool) throws {
    let space = DuelSpace.house(shortcutOpen: shortcutOpen)
    var actor = fighter([2.8, -3])
    for goal in [fighter([-3.5, -1.5], level: .upper), fighter([-12.5, -4], level: .cellar)] {
      for _ in 0..<12000 {
        if actor.location.stair == nil && actor.location.level == goal.location.level,
          simd_distance(actor.position, goal.position) < 0.05
        {
          break
        }
        let target = try #require(space.waypoint(from: actor, to: goal))
        let difference = target - actor.position
        let before = actor.position
        let oldHeight = actor.location.elevation(at: before)
        actor.position = space.move(
          from: before, location: &actor.location,
          delta: simd_normalize(difference) * 1.6 / 120)
        #expect(simd_distance(before, actor.position) < 0.014)
        #expect(abs(oldHeight - actor.location.elevation(at: actor.position)) < 0.02)
      }
      #expect(actor.location.stair == nil && actor.location.level == goal.location.level)
      #expect(simd_distance(actor.position, goal.position) < 0.05)
    }
  }

  @Test(arguments: [Float(-1), Float(1)], [42, 45, 48])
  func diagonalEntriesCanReachBothFloorsAndReturn(side: Float, degrees: Int) {
    let space = DuelSpace.house(shortcutOpen: false)
    for stair in DungeonLayout.stairs {
      var location = DuelLocation(level: stair.from)
      var point = stair.start - stair.direction * 0.55 - SIMD2(side * 0.2, 0)
      for forward in [true, false] {
        let destination = forward ? stair.to : stair.from
        let angle = Float(degrees) * .pi / 180
        let direction =
          (forward ? stair.direction : -stair.direction) * cos(angle)
          + SIMD2<Float>(side * sin(angle), 0)
        for _ in 0..<1200 {
          point = space.move(from: point, location: &location, delta: direction * 2.8 / 120)
          if location.level == destination && location.stair == nil { break }
        }
        #expect(location.level == destination && location.stair == nil)
      }
    }
  }

  @Test func aClosedRearDoorRequiresADetourAndInvalidUpperTargetsStayUnreachable() throws {
    let outside = fighter([-20, -3])
    let inside = fighter([-17, -3])
    let open = DuelSpace.house(shortcutOpen: true)
    let closed = DuelSpace.house(shortcutOpen: false)
    #expect(open.waypoint(from: outside, to: inside) == inside.position)
    let detour = try #require(closed.waypoint(from: outside, to: inside))
    #expect(detour != inside.position)
    #expect(closed.collision(at: outside.location).canTraverse(from: outside.position, to: detour))
    #expect(closed.waypoint(from: outside, to: fighter([4, -2], level: .upper)) == nil)
  }

  @Test func stackedFloorsAndSolidWallsCannotCreateContact() {
    let space = DuelSpace.house(shortcutOpen: false)
    let ground = fighter([-3, -2])
    #expect(!space.canContact(from: ground, to: fighter([-3, -2], level: .upper)))
    #expect(!space.canContact(from: fighter([1.4, -3]), to: fighter([2.8, -3])))
    #expect(space.canContact(from: fighter([1.4, 0.75]), to: fighter([2.8, 0.75])))
    var ramp = fighter([0.8, -0.7])
    ramp.location.stair = 0
    #expect(space.canContact(from: ramp, to: fighter([0.8, 0.1])))
  }

  @Test(arguments: DungeonLayout.stairs)
  func warningPatchesKeepRampsAndFullEndpointFloorsAtTheirRealHeights(stair: DungeonLayout.Stair) {
    let space = DuelSpace.house(shortcutOpen: false)
    let rampLocation = DuelLocation(level: stair.from, stair: stair.id)
    let surface = space.warningSurface(at: rampLocation)
    let middle = (stair.start + stair.end) / 2
    #expect(
      surface.patches.contains {
        $0.location == rampLocation && $0.bounds.contains(middle)
          && $0.elevation(at: middle) == stair.elevation(at: middle)
      })
    for (point, level) in [
      (stair.start - stair.direction * 1.6, stair.from),
      (stair.end + stair.direction * 0.4, stair.to),
    ] {
      #expect(
        surface.patches.contains {
          $0.location == DuelLocation(level: level) && $0.bounds.contains(point)
            && $0.elevation(at: point) == DungeonLayout.level(level).elevation
        })
    }
    // A flat endpoint is not assigned the ramp's clamped Z-based height off to the side.
    let flat = stair.id == 0 ? SIMD2<Float>(-3, -2) : SIMD2<Float>(-12.5, -4)
    #expect(
      surface.patches.contains {
        $0.location == DuelLocation(level: stair.to) && $0.bounds.contains(flat)
          && $0.elevation(at: flat) == DungeonLayout.level(stair.to).elevation
      })
    #expect(
      !surface.patches.contains {
        $0.location.stair == nil && $0.bounds.contains(middle)
      })
  }

  @Test(arguments: DungeonLayout.stairs)
  func warningsCoverFloorRampContactsInBothDirections(stair: DungeonLayout.Stair) throws {
    let space = DuelSpace.house(shortcutOpen: false)
    for (endpoint, outward, level, inward) in [
      (stair.start, -stair.direction, stair.from, stair.direction),
      (stair.end, stair.direction, stair.to, -stair.direction),
    ] {
      let floor = fighter(endpoint + outward * 0.6, level: level)
      var ramp = fighter(endpoint + inward * 0.6, level: level)
      ramp.location.stair = stair.id
      for (actor, target) in [(floor, ramp), (ramp, floor)] {
        try expectVisibleContact(space: space, actor: actor, target: target)
      }
      // The old 0.8m strip/end cap must not hide real contact farther onto a landing.
      let fartherFloor = fighter(endpoint + outward * 1.6, level: level)
      // The upper landing ends at its real outer wall before this farther point.
      if level != .upper {
        try expectVisibleContact(space: space, actor: ramp, target: fartherFloor)
      }
    }
  }

  @Test func floorWarningsIncludeTheReportedUpperRampContactAndLungeHeightRange() throws {
    let space = DuelSpace.house(shortcutOpen: false)
    let floor = fighter([0.8, 0.1])
    var ramp = fighter([0.8, -1.1])
    ramp.location.stair = 0
    #expect(abs(ramp.location.elevation(at: ramp.position) - 0.514286) < 0.00001)
    try expectVisibleContact(space: space, actor: floor, target: ramp)
    try expectVisibleContact(space: space, actor: ramp, target: floor)
    // A floor-origin thrust can climb higher before its active contact is sampled.
    var endLocation = floor.location
    let end = space.move(
      from: floor.position, location: &endLocation, delta: [0, -2], sliding: false)
    #expect(endLocation.stair == 0 && endLocation.elevation(at: end) > 0.8)
    let surface = space.warningSurface(at: floor.location)
    #expect(
      surface.patches.contains {
        $0.location.stair == 0 && $0.bounds.contains(end)
          && $0.elevation(at: end) == endLocation.elevation(at: end)
      })
    // Equal-height actors on either side of an actual hole cannot hit through it.
    #expect(!space.canContact(from: fighter([-1, -2]), to: fighter([1.3, -2])))
  }

  private func expectVisibleContact(space: DuelSpace, actor: DuelFighter, target: DuelFighter)
    throws
  {
    #expect(space.canContact(from: actor, to: target))
    let surface = space.warningSurface(at: actor.location)
    let patch = try #require(
      surface.patches.first {
        $0.location.stair == target.location.stair
          && ($0.location.stair != nil || $0.location.level == target.location.level)
          && $0.bounds.contains(target.position)
      })
    #expect(patch.elevation(at: target.position) == target.location.elevation(at: target.position))
    let triangle = AttackWarningGeometry.Triangle(
      a: target.position + [-0.005, -0.005], b: target.position + [0.005, -0.005],
      c: target.position + [0, 0.005])
    #expect(triangle.vertices.allSatisfy { patch.bounds.contains($0) })
    #expect(
      AttackWarningGeometry.isReachable(
        triangle, from: actor.position, floors: surface.floors, obstacles: patch.obstacles,
        radius: DuelArena.radius))
  }

  private func fighter(_ position: SIMD2<Float>, level: DungeonLayout.Level = .ground)
    -> DuelFighter
  {
    var result = DuelFighter(position: position, yaw: 0, health: 100)
    result.location = DuelLocation(level: level)
    return result
  }
}
