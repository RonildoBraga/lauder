#if DEBUG
  import CryptoKit
  import Foundation
  import Metal
  import RealityKit
  import UIKit
  import simd

  /// Bounded presentation experiment. The source boxes and their existing owners retain authority.
  @MainActor
  enum HouseTexturePilot {
    private(set) static var textureFacts: SpriteTextureFacts?
    struct Box: Codable, Equatable {
      let id: String
      let size: [Float]
      let position: [Float]
      let rotation: [Float]
      let colour: [Float]
      let kind: String
    }
    struct Snapshot: Codable {
      let version: Int
      let boxes: [Box]
    }
    struct Face: Codable { let rect: [Int] }
    struct Surface: Decodable {
      let id: String
      let faces: [Face]
    }
    struct Page: Decodable {
      let file: String
      let width: Int
      let height: Int
      let sha256: String
    }
    struct Atlas: Decodable {
      let version: Int
      let page: Page
      let boxes: [Surface]
    }
    struct Tracked {
      let entity: ModelEntity
      let size: SIMD3<Float>
      let colour: SIMD3<Float>
    }
    struct Piece {
      let source: Tracked
      let size: SIMD3<Float>
      let offset: SIMD3<Float>
      let painted: Bool
      let box: Box
    }

    // The nearest existing dividing wall west of the front entrance bounds the workshop.
    // Include its shell thickness, rather than copying another room layout into the bake.
    static var bounds: PartyMotion.Box {
      let left = DungeonLayout.groundWalls.filter {
        $0.bounds.maximum.x < DungeonLayout.firstEntry.x
          && $0.bounds.maximum.y - $0.bounds.minimum.y > 1
          && $0.bounds.maximum.x - $0.bounds.minimum.x < 0.5
      }.max { $0.bounds.maximum.x < $1.bounds.maximum.x }!
      return .init(
        minimum: [left.bounds.minimum.x, DungeonLayout.buildingBounds.minimum.y - 0.3],
        maximum: DungeonLayout.buildingBounds.maximum + SIMD2(repeating: 0.3))
    }

    static func pieces(_ tracked: [Tracked]) -> [Piece] {
      var result: [Piece] = []
      for source in tracked {
        let entity = source.entity
        let name = entity.name
        let kind: String
        if name.hasPrefix("environment.ground."), name.hasSuffix(".inside") {
          kind = "floor"
        } else if name.hasPrefix("environment.wall-base.ground.") {
          kind = "base"
        } else if name.hasPrefix("environment.wall-top.ground.") {
          kind = "wall"
        } else if name == "environment.workshop-mark" {
          kind = "mark"
        } else if name == "environment.stairs.0" {
          kind = "stair"
        } else if name.hasPrefix("environment.tread.0.") {
          kind = "tread"
        } else {
          continue
        }
        let rotated = kind == "stair"
        let low = entity.position - source.size / 2
        let high = entity.position + source.size / 2
        let cutsX =
          rotated ? [low.x, high.x] : cuts(low.x, high.x, bounds.minimum.x, bounds.maximum.x)
        let cutsZ =
          rotated ? [low.z, high.z] : cuts(low.z, high.z, bounds.minimum.y, bounds.maximum.y)
        for x in 0..<cutsX.count - 1 {
          for z in 0..<cutsZ.count - 1 {
            let centre = SIMD3<Float>(
              (cutsX[x] + cutsX[x + 1]) / 2, entity.position.y,
              (cutsZ[z] + cutsZ[z + 1]) / 2)
            let size = SIMD3<Float>(cutsX[x + 1] - cutsX[x], source.size.y, cutsZ[z + 1] - cutsZ[z])
            let painted = bounds.contains([centre.x, centre.z])
            let q = entity.orientation.vector
            let box = Box(
              id: "\(name).\(x).\(z)", size: array(size), position: array(centre),
              rotation: [q.x, q.y, q.z, q.w], colour: array(source.colour), kind: kind)
            result.append(
              Piece(
                source: source, size: size, offset: centre - entity.position,
                painted: painted, box: box))
          }
        }
      }
      return result
    }

    static func snapshot(_ tracked: [Tracked]) -> Snapshot {
      Snapshot(
        version: 1, boxes: pieces(tracked).filter(\.painted).map(\.box).sorted { $0.id < $1.id })
    }

    private static func cuts(_ low: Float, _ high: Float, _ a: Float, _ b: Float) -> [Float] {
      [low] + [a, b].filter { $0 > low + 0.00001 && $0 < high - 0.00001 } + [high]
    }

    static let axes: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
      ([1, 0, 0], [0, 0, -1], [0, 1, 0]), ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
      ([0, 1, 0], [1, 0, 0], [0, 0, -1]), ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
      ([0, 0, 1], [1, 0, 0], [0, 1, 0]), ([0, 0, -1], [-1, 0, 0], [0, 1, 0]),
    ]

    /// A continuous shell must not acquire a lighting boundary on its outside face or cap.
    /// Only its room-facing side participates; surfaces at real room corners can be fully baked.
    static func paintedFaces(_ piece: Piece) -> Set<Int> {
      guard piece.painted else { return [] }
      let shell = piece.box.kind == "wall" || piece.box.kind == "base"
      let crossesRoom = piece.source.size.x > bounds.maximum.x - bounds.minimum.x
      if shell && crossesRoom {
        return piece.source.entity.position.z < DungeonLayout.buildingBounds.minimum.y ? [4] : [5]
      }
      return Set(0..<6)
    }

    /// Only the original six exterior planes survive a subdivision; no new interior faces.
    static func descriptor(
      _ piece: Piece, faces: [Face]?, page: Page?,
      include: Set<Int> = Set(0..<6)
    ) -> MeshDescriptor {
      var points: [SIMD3<Float>] = []
      var normals: [SIMD3<Float>] = []
      var uvs: [SIMD2<Float>] = []
      var indices: [UInt32] = []
      let signs: [SIMD2<Float>] = [[-1, -1], [1, -1], [-1, 1], [1, 1]]
      for (index, axes) in axes.enumerated() {
        guard include.contains(index) else { continue }
        let (normal, across, up) = axes
        let plane = piece.offset + normal * piece.size / 2
        guard abs(simd_dot(plane - normal * piece.source.size / 2, normal)) < 0.00001 else {
          continue
        }
        let start = UInt32(points.count)
        for sign in signs {
          points.append(piece.offset + (normal + sign.x * across + sign.y * up) * piece.size / 2)
          normals.append(normal)
          if let faces, let page {
            let r = faces[index].rect
            uvs.append([
              (Float(r[0]) + (sign.x + 1) / 2 * Float(r[2])) / Float(page.width),
              1 - (Float(r[1]) + (1 - sign.y) / 2 * Float(r[3])) / Float(page.height),
            ])
          } else {
            uvs.append(.zero)
          }
        }
        indices += [0, 1, 2, 2, 1, 3].map { start + $0 }
      }
      var mesh = MeshDescriptor(name: piece.box.id)
      mesh.positions = .init(points)
      mesh.normals = .init(normals)
      mesh.textureCoordinates = .init(uvs)
      mesh.primitives = .triangles(indices)
      return mesh
    }

    static func apply(_ tracked: [Tracked], bundle: Bundle = .main) async throws {
      let url = try resource("house-pilot-atlas", extension: "json", bundle: bundle)
      let atlas = try JSONDecoder().decode(Atlas.self, from: Data(contentsOf: url))
      let original = try JSONDecoder().decode(
        Snapshot.self,
        from: Data(
          contentsOf:
            resource("house-pilot-geometry", extension: "json", bundle: bundle)))
      guard original.boxes == snapshot(tracked).boxes, atlas.version == 1,
        atlas.boxes.count == original.boxes.count,
        Set(atlas.boxes.map(\.id)) == Set(original.boxes.map(\.id)),
        atlas.boxes.allSatisfy({ $0.faces.count == 6 && $0.faces.allSatisfy { $0.rect.count == 4 } }
        )
      else {
        throw SpriteAtlas.Failure.invalid("house pilot layout/UVs changed; regenerate the bake")
      }
      let image = try resource("house-pilot-atlas", extension: "png", bundle: bundle)
      let hash = SHA256.hash(data: try Data(contentsOf: image)).map { String(format: "%02x", $0) }
        .joined()
      guard hash == atlas.page.sha256 else {
        throw SpriteAtlas.Failure.invalid("house texture hash")
      }
      let texture = try await TextureResource(
        contentsOf: image,
        options:
          .init(semantic: .color, compression: .none, mipmapsMode: .none))
      guard texture.width == atlas.page.width, texture.height == atlas.page.height,
        texture.mipmapLevelCount == 1, texture.width * texture.height * 4 <= 8 * 1_048_576,
        texture.depth == 1, texture.arrayLength == 1, texture.textureType == .type2D,
        [MTLPixelFormat.rgba8Unorm, .rgba8Unorm_srgb, .bgra8Unorm, .bgra8Unorm_srgb].contains(
          texture.pixelFormat)
      else { throw SpriteAtlas.Failure.invalid("house texture shape/budget") }
      var material = UnlitMaterial(applyPostProcessToneMap: false)
      material.color = .init(texture: .init(texture))
      let surfaces = Dictionary(uniqueKeysWithValues: atlas.boxes.map { ($0.id, $0) })
      // Prepare everything before replacing any parent model, so failure cannot leave half a room.
      var children: [(ModelEntity, ModelEntity)] = []
      let selected = pieces(tracked)
      let paintedParents = Set(
        selected.filter(\.painted).map { ObjectIdentifier($0.source.entity) })
      for piece in selected where paintedParents.contains(ObjectIdentifier(piece.source.entity)) {
        let painted = paintedFaces(piece)
        for textured in [true, false] {
          let included = textured ? painted : Set(0..<6).subtracting(painted)
          guard !included.isEmpty else { continue }
          let descriptor = descriptor(
            piece,
            faces: textured ? surfaces[piece.box.id]?.faces : nil,
            page: atlas.page, include: included)
          let mesh = try MeshResource.generate(from: [descriptor])
          let materials: [any Material] =
            textured ? [material] : piece.source.entity.model!.materials
          let child = ModelEntity(mesh: mesh, materials: materials)
          child.name = piece.box.id + (textured ? ".baked" : ".live")
          children.append((piece.source.entity, child))
        }
      }
      for (parent, child) in children {
        parent.model = nil
        parent.addChild(child)
      }
      textureFacts = SpriteTextureFacts(
        file: atlas.page.file, sha256: hash,
        width: texture.width, height: texture.height, depth: texture.depth,
        arrayLength: texture.arrayLength, mipmapLevelCount: texture.mipmapLevelCount,
        pixelFormat: String(describing: texture.pixelFormat),
        textureType: String(describing: texture.textureType),
        logicalTexelBytes: texture.width * texture.height * 4)
    }

    private static func resource(_ name: String, extension ext: String, bundle: Bundle) throws
      -> URL
    {
      guard let url = bundle.url(forResource: name, withExtension: ext) else {
        throw SpriteAtlas.Failure.invalid("missing house pilot resource \(name)")
      }
      return url
    }
    private static func array(_ p: SIMD3<Float>) -> [Float] { [p.x, p.y, p.z] }
  }
#endif
