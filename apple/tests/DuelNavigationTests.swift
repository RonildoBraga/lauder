import Testing
import simd

@testable import Lauder

struct DuelNavigationTests {
  @Test(arguments: [false, true])
  func navigationUsesRealGroundDoorwaysWithoutTeleporting(shortcutOpen: Bool) throws {
    let space = DuelSpace.house(shortcutOpen: shortcutOpen)
    var actor = fighter([2.8, -3])
    for goal in [fighter(DungeonLayout.healingPosition), fighter(DungeonLayout.suppliesPosition)] {
      for _ in 0..<12000 {
        if simd_distance(actor.position, goal.position) < 0.05 { break }
        let target = try #require(space.waypoint(from: actor, to: goal))
        let difference = target - actor.position
        let before = actor.position
        actor.position = space.move(
          from: before, location: &actor.location,
          delta: simd_normalize(difference) * 1.6 / 120)
        #expect(simd_distance(before, actor.position) < 0.014)
        #expect(actor.location.level == .ground && actor.location.stair == nil)
        #expect(actor.location.elevation(at: actor.position) == 0)
      }
      #expect(simd_distance(actor.position, goal.position) < 0.05)
    }
  }

  @Test func closedRearDoorRequiresARealDetour() throws {
    let outside = fighter([-20, -3])
    let inside = fighter([-17, -3])
    let open = DuelSpace.house(shortcutOpen: true)
    let closed = DuelSpace.house(shortcutOpen: false)
    #expect(open.waypoint(from: outside, to: inside) == inside.position)
    let detour = try #require(closed.waypoint(from: outside, to: inside))
    #expect(detour != inside.position)
    #expect(closed.collision(at: outside.location).canTraverse(from: outside.position, to: detour))
  }

  @Test func solidWallsBlockContactWhileActualDoorOpeningsAllowIt() {
    let space = DuelSpace.house(shortcutOpen: false)
    #expect(!space.canContact(from: fighter([1.4, -3]), to: fighter([2.8, -3])))
    #expect(space.canContact(from: fighter([1.4, 0.75]), to: fighter([2.8, 0.75])))
    #expect(
      space.canContact(from: fighter([-1, -2]), to: fighter([1.3, -2])),
      "the retired stair opening is continuous walkable ground")
  }

  @Test func oldStairSitesHaveFullHeightZeroWarningSurfaces() {
    let space = DuelSpace.house(shortcutOpen: false)
    let surface = space.warningSurface(at: .init())
    #expect(!surface.patches.isEmpty)
    for point: SIMD2<Float> in [[0.8, -2], [-15, -2]] {
      #expect(
        surface.patches.contains {
          $0.location == DuelLocation() && $0.bounds.contains(point) && $0.elevation(at: point) == 0
        })
    }
    #expect(surface.patches.allSatisfy { $0.location.stair == nil && $0.location.level == .ground })
  }

  @Test func freeGroundMovementKeepsBodyCollisionAndCanReverse() {
    let space = DuelSpace.house(shortcutOpen: true)
    for start: SIMD2<Float> in [[0.8, -0.5], [-15, -0.2]] {
      var location = DuelLocation()
      var point = start
      for direction: SIMD2<Float> in [[0, -1], [0, 1]] {
        for _ in 0..<120 {
          point = space.move(from: point, location: &location, delta: direction * 2.8 / 120)
          #expect(location == DuelLocation() && location.elevation(at: point) == 0)
        }
      }
      #expect(simd_distance(point, start) < 0.001)
    }
  }

  private func fighter(_ position: SIMD2<Float>) -> DuelFighter {
    DuelFighter(position: position, yaw: 0, health: 100)
  }
}
