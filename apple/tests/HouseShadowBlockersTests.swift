#if DEBUG
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct HouseShadowBlockersTests {
    private let positions: [[Float]] = [
      [-1, 0.95, -1], [-1, 0.95, 1], [-1, 1.05, -1], [-1, 1.05, 1],
      [1, 0.95, -1], [1, 0.95, 1], [1, 1.05, -1], [1, 1.05, 1],
    ]
    private let indices: [UInt32] = [
      0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1,
      2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3,
    ]

    @Test func windingPreservesThePhysicalShellAndFacesAwayFromTheCamera() throws {
      let camera = WorldCamera.offset(forPitch: 35)
      let away = try HouseShadowBlockers.cameraAwayIndices(
        positions: positions, indices: indices, cameraOffset: camera)
      #expect(away.count == indices.count)
      var changed = 0
      for start in stride(from: 0, to: indices.count, by: 3) {
        let original = Array(indices[start..<start + 3])
        let actual = Array(away[start..<start + 3])
        #expect(original.sorted() == actual.sorted())
        func vertex(_ index: UInt32) -> SIMD3<Float> {
          let point = positions[Int(index)]
          return SIMD3(point[0], point[1], point[2])
        }
        let before = simd_cross(
          vertex(original[1]) - vertex(original[0]), vertex(original[2]) - vertex(original[0]))
        let after = simd_cross(
          vertex(actual[1]) - vertex(actual[0]), vertex(actual[2]) - vertex(actual[0]))
        #expect(simd_dot(after, camera) < 0)
        if simd_dot(before, camera) < 0 {
          #expect(original == actual)
        } else {
          #expect(actual == [original[0], original[2], original[1]])
          changed += 1
        }
      }
      #expect(changed == 6)
    }

    @Test func rejectsMalformedBuffersAndDegenerateTriangles() {
      let camera = SIMD3<Float>(1, 1, 1)
      for (points, triangles) in [
        ([], [UInt32(0), 1, 2]),
        ([[Float(0), 0], [1, 0, 0], [0, 1, 0]], [0, 1, 2]),
        ([[Float.nan, 0, 0], [1, 0, 0], [0, 1, 0]], [0, 1, 2]),
        ([[Float.infinity, 0, 0], [1, 0, 0], [0, 1, 0]], [0, 1, 2]),
        (positions, [0, 1]), (positions, [0, 1, UInt32.max]), (positions, [0, 0, 1]),
        ([[Float(0), 0, 0], [1, 0, 0], [2, 0, 0]], [0, 1, 2]),
      ] {
        #expect(throws: HouseShadowBlockers.Failure.self) {
          try HouseShadowBlockers.cameraAwayIndices(
            positions: points, indices: triangles, cameraOffset: camera)
        }
      }
      for camera in [
        SIMD3<Float>.zero, [Float.nan, 1, 1], [1, Float.infinity, 1],
        [Float.greatestFiniteMagnitude, 1, 1],
      ] {
        #expect(throws: HouseShadowBlockers.Failure.self) {
          try HouseShadowBlockers.cameraAwayIndices(
            positions: positions, indices: indices, cameraOffset: camera)
        }
      }
    }

    @Test func proxyHasIndependentVisibilityAndOnlyShadowCastingAuthority() throws {
      let imageLight = Entity()
      imageLight.components.set(ImageBasedLightComponent(source: .none))
      let blockers = try HouseShadowBlockers(
        positions: positions, indices: indices, imageLight: imageLight)
      #expect(blockers.vertexCount == 8 && blockers.indexCount == 36)
      #expect(blockers.root.isEnabledInHierarchy)
      #expect(blockers.root.position == .zero && blockers.root.scale == SIMD3(repeating: 1))
      let model = try #require(blockers.root.children.first as? ModelEntity)
      #expect(model.components[CollisionComponent.self] == nil)
      #expect(model.components[RenderLayerComponent.self]?.layers == [HouseShadowBlockers.layer])
      #expect(model.components[DynamicLightShadowComponent.self]?.castsShadow == true)
      #expect(
        model.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === imageLight)
      let material = try #require(model.model?.materials.first as? PhysicallyBasedMaterial)
      #expect(material.faceCulling == .back)
      let owner = Entity()
      let cameraCutaway = Entity()
      owner.addChild(cameraCutaway)
      owner.addChild(blockers.root)
      cameraCutaway.isEnabled = false
      #expect(blockers.root.isEnabledInHierarchy && model.isEnabledInHierarchy)
    }
  }
#endif
