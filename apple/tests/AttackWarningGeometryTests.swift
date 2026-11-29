import Testing
import simd

@testable import Lauder

struct AttackWarningGeometryTests {
  private let floor = PartyMotion.Box(minimum: [-6, -6], maximum: [6, 6])

  @Test
  func aWallInsideTheOriginTriangleHullIsRejectedEvenWhenEveryVertexRayIsClear() {
    let origin = SIMD2<Float>(-3, 0)
    let triangle = AttackWarningGeometry.Triangle(a: [2, -2], b: [2, 2], c: [-1, 2])
    let wall = PartyMotion.Box(minimum: [0.6, -0.05], maximum: [0.8, 0.05])
    let collision = PartyMotion(radius: 0.1, obstacles: [wall])
    #expect(triangle.vertices.allSatisfy { collision.canTraverse(from: origin, to: $0) })
    #expect(
      !AttackWarningGeometry.isReachable(
        triangle, from: origin, floors: [floor], obstacles: [wall], radius: 0.1),
      "checking only vertices or their rays misses a wall inside the drawn primitive")
  }

  @Test
  func floorContainmentCoversInteriorsAndTheWholeOriginConnector() {
    let floors = [
      PartyMotion.Box(minimum: [-4, -1], maximum: [4, 0]),
      PartyMotion.Box(minimum: [-1, 0], maximum: [0, 4]),
    ]
    let triangle = AttackWarningGeometry.Triangle(a: [-3, -0.5], b: [-0.5, 3], c: [3, -0.5])
    #expect(triangle.vertices.allSatisfy { point in floors.contains { $0.contains(point) } })
    #expect(
      !AttackWarningGeometry.isReachable(
        triangle, from: [-0.5, -0.5], floors: floors, obstacles: [], radius: 0.1),
      "vertices on an L-shaped floor do not certify the void under the triangle interior")
    let separate = PartyMotion.Box(minimum: [2, 2], maximum: [4, 4])
    let remote = AttackWarningGeometry.Triangle(a: [2.5, 2.5], b: [3, 2.5], c: [3, 3])
    #expect(
      !AttackWarningGeometry.isReachable(
        remote, from: [-0.5, -0.5], floors: floors + [separate], obstacles: [], radius: 0.1),
      "a remote floor island cannot imply a reachable warning across the void")
  }

  @Test
  func collisionCertificateUsesRoundedSharedClearanceAndRejectsInvalidOrigins() {
    let wall = PartyMotion.Box(minimum: [0, 0], maximum: [1, 1])
    let triangle = AttackWarningGeometry.Triangle(
      a: [-0.4, -0.3], b: [-0.3, -0.4], c: [-0.4, -0.4])
    #expect(
      AttackWarningGeometry.isReachable(
        triangle, from: [-0.3, -0.3], floors: [floor], obstacles: [wall], radius: DuelArena.radius),
      "a circular footprint clears the corner even inside a square-expanded obstacle")
    #expect(
      !AttackWarningGeometry.isReachable(
        triangle, from: [-0.2, -0.2], floors: [floor], obstacles: [wall], radius: DuelArena.radius))
    #expect(
      !AttackWarningGeometry.isReachable(
        triangle, from: [.nan, 0], floors: [floor], obstacles: [], radius: DuelArena.radius))
  }

  @Test
  func aDoorwayThrustKeepsReachableFloorAcrossAdjoiningFloorPatches() {
    let action = DuelAction(kind: .thrust, direction: [1, 0])
    let profile = action.profile
    let envelope = AttackWarningGeometry.envelope(
      reach: profile.reach + action.lungeDistance, halfAngle: profile.halfAngle,
      radius: DuelArena.radius, segments: 12)
    let origin = SIMD2<Float>(1.8, 0.75)
    let obstacles = DungeonLayout.obstacles(shortcutOpen: false)
    let triangles = AttackWarningGeometry.reachable(
      envelope: envelope, origin: origin, direction: [1, 0],
      floors: DungeonLayout.floors, obstacles: obstacles, radius: DuelArena.radius)
    #expect(triangles.contains { $0.vertices.contains { $0.x > 2.5 } })
    #expect(
      triangles.allSatisfy {
        AttackWarningGeometry.isReachable(
          $0, from: origin, floors: DungeonLayout.floors, obstacles: obstacles,
          radius: DuelArena.radius)
      }, "the first-room origin and corridor cue may belong to different convex floor patches")
  }

  @Test(arguments: [DuelAction.Kind.sweep, .thrust])
  func partiallyBlockedEnvelopesRetainCertifiedPiecesAndTruthfulEmptyCases(kind: DuelAction.Kind) {
    let action = DuelAction(kind: kind, direction: [1, 0])
    let profile = action.profile
    let envelope = AttackWarningGeometry.envelope(
      reach: profile.reach + action.lungeDistance, halfAngle: profile.halfAngle,
      radius: DuelArena.radius,
      segments: kind == .sweep ? 32 : 12)
    // This geometry regression is independent of the playable house's changing stair plan.
    let floors = [PartyMotion.Box(minimum: [-6, -5], maximum: [2, 2])]
    let obstacles = [PartyMotion.Box(minimum: [2, -5.3], maximum: [2.3, 2.3])]
    let origin = SIMD2<Float>(0.6, -2)
    let triangles = AttackWarningGeometry.reachable(
      envelope: envelope, origin: origin, direction: [1, 0],
      floors: floors, obstacles: obstacles, radius: DuelArena.radius)
    #expect(!triangles.isEmpty, "a blocked outer edge must not hide the whole preparation cue")
    #expect(
      triangles.allSatisfy {
        AttackWarningGeometry.isReachable(
          $0, from: origin, floors: floors, obstacles: obstacles,
          radius: DuelArena.radius)
      })
    // Supplement the geometric certificate with a dense barycentric contact regression.
    let collision = PartyMotion(radius: DuelArena.radius, obstacles: obstacles)
    for triangle in triangles {
      for a in 0...6 {
        for b in 0...(6 - a) {
          let point =
            triangle.a * (Float(a) / 6) + triangle.b * (Float(b) / 6)
            + triangle.c * (Float(6 - a - b) / 6)
          #expect(floors.contains { $0.contains(point) })
          #expect(collision.canTraverse(from: origin, to: point))
        }
      }
    }
    #expect(
      AttackWarningGeometry.reachable(
        envelope: envelope, origin: [20, 20], direction: [1, 0], floors: floors,
        obstacles: obstacles, radius: DuelArena.radius
      ).isEmpty,
      "invalid/off-floor origins cannot be given a fake nonempty warning")
  }
}
