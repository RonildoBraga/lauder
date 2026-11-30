import CryptoKit
import Foundation
import RealityKit
import simd

/// Capture-matched surfaces give baked pixels their source depth at the fixed camera.
/// This is render geometry only: it never enters movement, contact or collision queries.
struct SpriteDepthMesh: Sendable {
  let positions: [SIMD3<Float>]
  let bodyPositions: [SIMD3<Float>]
  let normals: [SIMD3<Float>]
  let uvs: [SIMD2<Float>]
  let indices: [UInt32]

  init(frame: SpriteAtlas.Frame, atlas: SpriteAtlas, reflected: Bool = false) {
    let yaw = atlas.camera.yawDegrees * .pi / 180
    let pitch = atlas.camera.pitchDegrees * .pi / 180
    let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
    let up = SIMD3<Float>(-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
    let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
      ([1, 0, 0], [0, 0, -1], [0, 1, 0]),
      ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
      ([0, 1, 0], [1, 0, 0], [0, 0, -1]),
      ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
      ([0, 0, 1], [1, 0, 0], [0, 1, 0]),
      ([0, 0, -1], [-1, 0, 0], [0, 1, 0]),
    ]
    let signs: [SIMD2<Float>] = [[-1, -1], [1, -1], [-1, 1], [1, 1]]
    var points: [SIMD3<Float>] = []
    var bodyPoints: [SIMD3<Float>] = []
    let bodyNames = Set(MannequinLibrary.shared.proxies.map(\.name))
    var normalValues: [SIMD3<Float>] = []
    var coordinates: [SIMD2<Float>] = []
    var triangles: [UInt32] = []
    for box in frame.boxes {
      let isBody = bodyNames.contains(box.name)
      let q = simd_quatf(
        vector: SIMD4(box.rotation[0], box.rotation[1], box.rotation[2], box.rotation[3]))
      let centre = SIMD3<Float>(box.position[0], box.position[1], box.position[2])
      let size = SIMD3<Float>(box.size[0], box.size[1], box.size[2])
      for (normal, across, vertical) in faces {
        let start = UInt32(points.count)
        for sign in signs {
          let local = (normal + sign.x * across + sign.y * vertical) * 0.5 * size
          let point = centre + q.act(local)
          points.append(point)
          if isBody { bodyPoints.append(point) }
          normalValues.append(q.act(normal))
          let pixel = SIMD2<Float>(
            simd_dot(point, right) * atlas.pixelsPerMetre + frame.pivot[0],
            frame.pivot[1] - simd_dot(point, up) * atlas.pixelsPerMetre)
          coordinates.append([
            pixel.x / Float(frame.rect[2]),
            reflected ? pixel.y / Float(frame.rect[3]) : 1 - pixel.y / Float(frame.rect[3]),
          ])
        }
        let faceIndices: [UInt32] = [0, 1, 2, 2, 1, 3]
        triangles += faceIndices.map { start + $0 }
      }
    }
    positions = points
    var seen: Set<SIMD3<Float>> = []
    bodyPositions = bodyPoints.filter { seen.insert($0).inserted }
    normals = normalValues
    uvs = coordinates
    indices = triangles
  }

  @MainActor func resource(name: String) throws -> MeshResource {
    var descriptor = MeshDescriptor(name: name)
    descriptor.positions = .init(positions)
    descriptor.normals = .init(normals)
    descriptor.textureCoordinates = .init(uvs)
    descriptor.primitives = .triangles(indices)
    return try MeshResource.generate(from: [descriptor])
  }

  static func fingerprint(positions: [SIMD3<Float>], uvs: [SIMD2<Float>], indices: [UInt32])
    -> String
  {
    var bytes = Data()
    func append(_ value: UInt32) {
      var little = value.littleEndian
      withUnsafeBytes(of: &little) { bytes.append(contentsOf: $0) }
    }
    for point in positions {
      for value in [point.x, point.y, point.z] { append(value.bitPattern) }
    }
    for uv in uvs { for value in [uv.x, uv.y] { append(value.bitPattern) } }
    for index in indices { append(index) }
    return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }
}

#if DEBUG
  /// Snapshot read from RealityKit's bound public buffers, not from the requested capture.
  struct SpriteMeshBuffers {
    let positions: [SIMD3<Float>]
    let uvs: [SIMD2<Float>]
    let indices: [UInt32]
    var sha256: String {
      SpriteDepthMesh.fingerprint(positions: positions, uvs: uvs, indices: indices)
    }

    @MainActor init(_ mesh: MeshResource) {
      guard let model = mesh.contents.models.first, model.parts.count == 1,
        let part = model.parts.first, let coordinates = part.textureCoordinates,
        let triangles = part.triangleIndices
      else { preconditionFailure("The sprite must bind one complete checked mesh part") }
      positions = part.positions.elements
      uvs = coordinates.elements
      indices = triangles.elements
    }
  }

  struct SpriteMeshReport: Encodable, Sendable {
    let positions: [[Float]]
    let rawUVs: [[Float]]
    let mappedUVs: [[Float]]
    let indices: [UInt32]
    let worldPositions: [[Float]]
    let sha256: String
  }
#endif
