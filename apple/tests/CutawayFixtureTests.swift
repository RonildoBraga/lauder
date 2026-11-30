#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct CutawayFixtureTests {
    private func projection(at point: SIMD2<Float>) -> CameraProjection {
      CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: point,
        orthographicHeight: WorldCamera.orthographicHeight
      ).projection(aspect: 19.5 / 9)
    }

    @Test func tallSectionUsesTheHighestClearLevelAndKeepsItsRoomsIneligible() {
      for (point, expected): (SIMD2<Float>, Float) in [
        ([3, 3], 9), ([-2.7, -2.7], 0.28), ([-4, -4], 0.28), ([-9, -9], 6),
      ] {
        let fixture = CutawayFixture(kind: .tall)
        fixture.present(
          hero: [point.x, 0, point.y], projection: projection(at: point), deltaTime: 0)
        #expect(fixture.validationErrors.isEmpty)
        #expect(fixture.levels["tower"] == expected)
        #expect(!fixture.interiorVisible)
        #expect(fixture.capCount == (expected < 9 ? 1 : 0))
        #expect(fixture.fullRoofCount == (expected == 9 ? 1 : 0))
        for cap in fixture.capBounds {
          #expect(simd_distance(SIMD2(cap.minimum.x, cap.minimum.z), [-2, -2]) < 0.0001)
          #expect(simd_distance(SIMD2(cap.maximum.x, cap.maximum.z), [2, 2]) < 0.0001)
          #expect(abs(cap.maximum.y - (expected - 0.006)) < 0.0001)
        }
      }
    }

    @Test func separatePassageSectionsDoNotCapTheOutdoorGap() {
      let fixture = CutawayFixture(kind: .passage)
      fixture.present(hero: .zero, projection: projection(at: .zero), deltaTime: 0)
      #expect(fixture.validationErrors.isEmpty)
      #expect(fixture.levels["west"] == 9 && fixture.levels["east"] == 0.28)
      #expect(fixture.capCount == 1 && fixture.fullRoofCount == 1)
      #expect(!fixture.interiorVisible)
      for cap in fixture.capBounds {
        #expect(cap.minimum.x >= 1.1 - 0.0001 || cap.maximum.x <= -1.1 + 0.0001)
      }
    }

    @Test func fullRoofsSealTheWallsWithoutCoplanarTopFaces() throws {
      for kind: CutawayFixture.Kind in [.tall, .passage] {
        let fixture = CutawayFixture(kind: kind, control: .closed)
        fixture.present(hero: .zero, projection: projection(at: .zero), deltaTime: 0)
        #expect(fixture.validationErrors.isEmpty)
        #expect(fixture.capCount == 0)
        let sections = fixture.root.children.filter {
          $0.children.contains(where: { $0.name.hasSuffix(".roof") })
        }
        #expect(sections.count == (kind == .tall ? 1 : 2))
        for section in sections {
          let roof = try #require(section.children.first(where: { $0.name.hasSuffix(".roof") }))
          let id = String(section.name.dropFirst("cutaway.fixture.".count))
          let fullHeight = try #require(fixture.levels[id])
          let roofBounds = roof.visualBounds(relativeTo: fixture.root)
          let topWalls = section.children.filter { $0.name.contains(".wall.3.") }
          #expect(topWalls.count == 4)
          for wall in topWalls {
            let wallBounds = wall.visualBounds(relativeTo: fixture.root)
            // Read the actual mesh bounds: the roof must overlap every wall, but its
            // visible top must sit below their top planes by more than rounding noise.
            #expect(roofBounds.max.y + 0.001 < wallBounds.max.y)
            #expect(roofBounds.min.y > wallBounds.min.y)
            #expect(roofBounds.min.x <= wallBounds.min.x + 0.0001)
            #expect(roofBounds.max.x >= wallBounds.max.x - 0.0001)
            #expect(roofBounds.min.z <= wallBounds.min.z + 0.0001)
            #expect(roofBounds.max.z >= wallBounds.max.z - 0.0001)
            #expect(abs(wallBounds.max.y - fullHeight) < 0.0001)
          }
        }
      }
    }

    @Test func closedAndBaseReferencesAreExplicitAndUseTheSameRegisteredGeometry() {
      let point = SIMD2<Float>(-9, -9)
      let closed = CutawayFixture(kind: .tall, control: .closed)
      let base = CutawayFixture(kind: .tall, control: .base)
      let normal = CutawayFixture(kind: .tall)
      let uniform = CutawayFixture(kind: .tall, uniformCap: true)
      for fixture in [closed, base, normal, uniform] {
        fixture.present(
          hero: [point.x, 0, point.y], projection: projection(at: point), deltaTime: 0)
        #expect(fixture.validationErrors.isEmpty && !fixture.interiorVisible)
      }
      #expect(closed.capCount == 0 && closed.levels["tower"] == 9)
      #expect(base.capCount == 1 && base.levels["tower"] == 0.28)
      #expect(normal.levels["tower"] == 6 && uniform.levels == normal.levels)
      #expect(normal.capBounds.count == uniform.capBounds.count)
      for (a, b) in zip(normal.capBounds, uniform.capBounds) {
        #expect(a.minimum == b.minimum && a.maximum == b.maximum)
      }
    }

    @Test func fixturesNeverAddCollisionOrChangeThePlayableHouse() {
      let before = DungeonLayout.obstacles(shortcutOpen: false)
      let fixture = CutawayFixture(kind: .passage)
      var pending = [fixture.root]
      while let entity = pending.popLast() {
        #expect(entity.components[CollisionComponent.self] == nil)
        #expect(entity.components[PhysicsBodyComponent.self] == nil)
        pending.append(contentsOf: entity.children)
      }
      let after = DungeonLayout.obstacles(shortcutOpen: false)
      #expect(before.map(\.minimum) == after.map(\.minimum))
      #expect(before.map(\.maximum) == after.map(\.maximum))
    }
  }
#endif
