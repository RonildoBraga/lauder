#if DEBUG
  import Foundation
  import Testing
  import simd

  @testable import Lauder

  struct SpriteDepthMeshTests {
    @Test func allCapturedCornersHaveSourceDepthAndTheSameProjectedPixels() throws {
      let atlas = try SpriteAtlas.load()
      let pitch = atlas.camera.pitchDegrees * .pi / 180
      let yaw = atlas.camera.yawDegrees * .pi / 180
      let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
      let up = SIMD3<Float>(-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
      for frame in atlas.frames {
        let mesh = SpriteDepthMesh(frame: frame, atlas: atlas)
        #expect(mesh.positions.count == 504 && mesh.uvs.count == 504)
        #expect(mesh.indices.count == 756 && mesh.indices.allSatisfy { $0 < 504 })
        var expected: [SIMD3<Float>] = []
        for box in frame.boxes {
          let q = simd_quatf(
            vector: SIMD4(box.rotation[0], box.rotation[1], box.rotation[2], box.rotation[3]))
          for x in [-Float(0.5), 0.5] {
            for y in [-Float(0.5), 0.5] {
              for z in [-Float(0.5), 0.5] {
                expected.append(
                  SIMD3<Float>(box.position[0], box.position[1], box.position[2])
                    + q.act([x * box.size[0], y * box.size[1], z * box.size[2]]))
              }
            }
          }
        }
        for index in mesh.positions.indices {
          let point = mesh.positions[index]
          #expect(expected.contains { simd_distance(point, $0) < 0.000001 })
          let uv = mesh.uvs[index]
          let pixel = SIMD2<Float>(uv.x * Float(frame.rect[2]), (1 - uv.y) * Float(frame.rect[3]))
          let projected = SIMD2<Float>(
            simd_dot(point, right) * atlas.pixelsPerMetre + frame.pivot[0],
            frame.pivot[1] - simd_dot(point, up) * atlas.pixelsPerMetre)
          #expect(simd_distance(pixel, projected) < 0.0001)
        }
        for triangle in stride(from: 0, to: mesh.indices.count, by: 3) {
          let a = Int(mesh.indices[triangle])
          let b = Int(mesh.indices[triangle + 1])
          let c = Int(mesh.indices[triangle + 2])
          let cross = simd_cross(
            mesh.positions[b] - mesh.positions[a], mesh.positions[c] - mesh.positions[a])
          #expect(simd_dot(cross, mesh.normals[a]) > 0)
        }
      }
    }

    @Test func knownFlatFloorFailureKeepsTheSameProjectionWithoutNegativeSourceFeet() throws {
      let atlas = try SpriteAtlas.load()
      let frame = atlas.frame(clip: "run", direction: 3, sample: 6)
      let flatBottom =
        (frame.pivot[1] - Float(frame.alphaBounds[3] - 1))
        / atlas.pixelsPerMetre / cos(atlas.camera.pitchDegrees * .pi / 180)
      #expect(flatBottom < -0.02)
      let mesh = SpriteDepthMesh(frame: frame, atlas: atlas)
      #expect(mesh.positions.allSatisfy { $0.y >= -0.00001 })
      let depths = mesh.positions.map { $0.x + $0.z }
      #expect(depths.max()! - depths.min()! > 0.5)
    }

    @Test func invalidDepthGeometryOrCropCannotReachTheRenderer() throws {
      let url = try #require(Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
      let original = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      for mutation in ["missing-box", "duplicate-box", "zero-size", "rotation", "crop-pivot"] {
        var data = original
        var frames = data["frames"] as! [[String: Any]]
        var frame = frames[0]
        var boxes = frame["boxes"] as! [[String: Any]]
        switch mutation {
        case "missing-box": boxes.removeLast()
        case "duplicate-box": boxes[1] = boxes[0]
        case "zero-size": boxes[0]["size"] = [0, 0.1, 0.1]
        case "rotation": boxes[0]["rotation"] = [0, 0, 0, 2]
        default: frame["pivot"] = [0, 0]
        }
        frame["boxes"] = boxes
        frames[0] = frame
        data["frames"] = frames
        let bytes = try JSONSerialization.data(withJSONObject: data)
        let decoded = try JSONDecoder().decode(SpriteAtlas.self, from: bytes)
        #expect(throws: SpriteAtlas.Failure.self) { try decoded.validate() }
      }
    }
  }
#endif
