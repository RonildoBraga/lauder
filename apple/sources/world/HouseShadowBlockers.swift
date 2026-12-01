#if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
  import RealityKit
  import simd

  /// Full physical geometry kept outside camera-cutaway parents. The fixed orthographic viewer
  /// back-culls every triangle; a light's explicit double-sided shadow pass still sees the shell.
  @MainActor
  final class HouseShadowBlockers {
    enum Failure: Error { case invalid(String) }

    static let layer = RenderLayer("lauder.house-lighting.shadow-blockers")
    let root = Entity()
    let vertexCount: Int
    let indexCount: Int

    init(
      positions: [[Float]], indices: [UInt32], imageLight: Entity,
      cameraOffset: SIMD3<Float> = WorldCamera.offset(forPitch: 35)
    ) throws {
      let away = try Self.cameraAwayIndices(
        positions: positions, indices: indices, cameraOffset: cameraOffset)
      vertexCount = positions.count
      indexCount = away.count
      var descriptor = MeshDescriptor(name: "house-physical-shadow-shell")
      descriptor.positions = .init(positions.map { SIMD3($0[0], $0[1], $0[2]) })
      descriptor.primitives = .triangles(away)
      var material = PhysicallyBasedMaterial()
      material.baseColor = .init(tint: .black)
      material.roughness = .init(floatLiteral: 1)
      material.blending = .opaque
      material.faceCulling = .back
      let model = ModelEntity(
        mesh: try MeshResource.generate(from: [descriptor]), materials: [material])
      model.name = "house-lighting.shadow-blockers.mesh"
      model.components.set(RenderLayerComponent(layer: Self.layer))
      model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
      model.components.set(DynamicLightShadowComponent(castsShadow: true))
      root.name = "house-lighting.shadow-blockers"
      root.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0))
      root.addChild(model)
    }

    /// Only winding changes: positions and the physical triangle footprints stay unchanged.
    /// Callers must keep this world-space mesh unrotated and the camera orientation fixed.
    nonisolated static func cameraAwayIndices(
      positions: [[Float]], indices: [UInt32], cameraOffset: SIMD3<Float>
    ) throws -> [UInt32] {
      guard positions.count >= 3, positions.count <= 100_000,
        positions.allSatisfy({ $0.count == 3 && $0.allSatisfy { $0.isFinite && abs($0) <= 100 } }),
        !indices.isEmpty, indices.count <= 600_000, indices.count.isMultiple(of: 3),
        indices.allSatisfy({ $0 < UInt32(positions.count) }),
        cameraOffset.x.isFinite, cameraOffset.y.isFinite, cameraOffset.z.isFinite,
        simd_length_squared(cameraOffset).isFinite,
        simd_length_squared(cameraOffset) > 0.000001
      else { throw Failure.invalid("unsafe physical shadow geometry or camera") }
      let vertices = positions.map { SIMD3($0[0], $0[1], $0[2]) }
      var result = indices
      for start in stride(from: 0, to: indices.count, by: 3) {
        let a = vertices[Int(indices[start])]
        let b = vertices[Int(indices[start + 1])]
        let c = vertices[Int(indices[start + 2])]
        let normal = simd_cross(b - a, c - a)
        guard simd_length_squared(normal) > 0.000000000001 else {
          throw Failure.invalid("degenerate physical shadow triangle")
        }
        if simd_dot(normal, cameraOffset) >= 0 { result.swapAt(start + 1, start + 2) }
      }
      return result
    }
  }
#endif
