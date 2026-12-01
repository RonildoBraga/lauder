import CryptoKit
import Foundation
import Metal
import RealityKit
import UIKit
import simd

/// Fixed-camera pictures on capture-matched depth geometry. These boxes never own collision.
@MainActor
enum EnvironmentSprites {
  struct Box: Codable, Equatable, Sendable {
    let id: String
    let size: [Float]
    let position: [Float]
    let rotation: [Float]
    let colour: [Float]
    let unlit: Bool
  }
  struct Snapshot: Codable, Equatable, Sendable {
    let version: Int
    let boxes: [Box]
  }
  struct Binding {
    let entity: ModelEntity
    let box: Box
  }
  struct Instance: Decodable {
    let id: String
    let archetype: String
    let size: [Float]
    let position: [Float]
    let rotation: [Float]
    let colour: [Float]
    let unlit: Bool
    var box: Box {
      .init(
        id: id, size: size, position: position, rotation: rotation, colour: colour, unlit: unlit)
    }
  }
  struct Frame: Decodable {
    let id: String
    let page: Int
    let rect: [Int]
    let pivot: [Float]
    let box: SpriteAtlas.Box
    let unlit: Bool
  }
  struct Atlas: Decodable {
    let version: Int
    let camera: SpriteAtlas.Camera
    let pixelsPerMetre: Float
    let mipmaps: Bool
    let rgba8BaseBytes: Int
    let pages: [SpriteAtlas.Page]
    let instances: [Instance]
    let frames: [Frame]

    func validate(snapshot: Snapshot) throws {
      try require(version == 1 && !mipmaps && pixelsPerMetre == 40, "capture format/scale")
      try require(camera.pitchDegrees == 35 && camera.yawDegrees == 45, "fixed camera")
      try require(
        !frames.isEmpty && frames.count <= 512 && !pages.isEmpty && pages.count <= 8,
        "bounded environment capture")
      try require(
        snapshot.version == 1 && !snapshot.boxes.isEmpty
          && snapshot.boxes.allSatisfy { !$0.id.isEmpty }, "current source snapshot")
      try require(
        Set(instances.map(\.id)).count == instances.count
          && instances.map(\.box).sorted { $0.id < $1.id } == snapshot.boxes,
        "complete current house geometry/visibility ownership")
      let names = Set(frames.map(\.id))
      try require(
        names.count == frames.count && names == Set(instances.map(\.archetype)),
        "one used frame per archetype")
      var bytes = 0
      for (index, page) in pages.enumerated() {
        try require(
          page.file == "house-sprites-\(index).png" && page.size.count == 2
            && page.size.allSatisfy { $0 > 0 && $0 <= 2048 }
            && page.sha256.count == 64 && page.sha256.allSatisfy(\.isHexDigit), "page metadata")
        bytes += page.size[0] * page.size[1] * 4
      }
      try require(bytes == rgba8BaseBytes && bytes <= 32 * 1_048_576, "house logical RGBA bound")
      for frame in frames {
        try require(
          pages.indices.contains(frame.page) && frame.rect.count == 4
            && frame.rect[0] >= 0 && frame.rect[1] >= 0 && frame.rect[2] > 0 && frame.rect[3] > 0
            && frame.pivot.count == 2 && frame.pivot.allSatisfy(\.isFinite), "frame coordinates")
        let size = pages[frame.page].size
        try require(
          frame.rect[0] + frame.rect[2] <= size[0]
            && frame.rect[1] + frame.rect[3] <= size[1], "frame page bounds")
        let box = frame.box
        try require(
          box.size.count == 3 && box.size.allSatisfy { $0.isFinite && $0 > 0 }
            && box.rotation.count == 4 && box.rotation.allSatisfy(\.isFinite)
            && abs(box.rotation.reduce(0) { $0 + $1 * $1 } - 1) < 0.00001
            && box.colour.count == 3
            && box.colour.allSatisfy { $0.isFinite && (0...1).contains($0) },
          "finite capture geometry")
        for instance in instances where instance.archetype == frame.id {
          try require(
            frame.box.position == [0, 0, 0] && frame.box.size == instance.size
              && frame.box.rotation == instance.rotation && frame.box.colour == instance.colour
              && frame.unlit == instance.unlit, "capture matches translated instance")
        }
      }
    }
  }

  nonisolated static func require(_ condition: Bool, _ reason: String) throws {
    if !condition { throw SpriteAtlas.Failure.invalid("house sprites: " + reason) }
  }

  static func binding(
    _ entity: ModelEntity, size: SIMD3<Float>, colour: SIMD3<Float>, relativeTo root: Entity,
    id: String? = nil, unlit: Bool = false
  ) -> Binding {
    var q = entity.orientation(relativeTo: root).vector
    if q.w < 0 { q = -q }
    let position = entity.position(relativeTo: root)
    return .init(
      entity: entity,
      box: .init(
        id: id ?? entity.name, size: [size.x, size.y, size.z],
        position: [position.x, position.y, position.z], rotation: [q.x, q.y, q.z, q.w],
        colour: [colour.x, colour.y, colour.z], unlit: unlit))
  }

  static func snapshot(_ bindings: [Binding]) -> Snapshot {
    .init(version: 1, boxes: bindings.map(\.box).sorted { $0.id < $1.id })
  }

  /// Register primitive groups built outside EnvironmentPresentation, such as gate bars.
  static func bindings(in group: Entity, relativeTo root: Entity) -> [Binding] {
    var result: [Binding] = []
    func visit(_ entity: Entity, path: String) {
      if let model = entity as? ModelEntity, let component = model.model {
        let colour: UIColor
        let unlit: Bool
        if let material = component.materials.first as? SimpleMaterial {
          colour = material.color.tint
          unlit = false
        } else if let material = component.materials.first as? UnlitMaterial {
          colour = material.color.tint
          unlit = true
        } else {
          preconditionFailure("The house sprite source must declare its primitive material")
        }
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        colour.getRed(&r, green: &g, blue: &b, alpha: &a)
        result.append(
          binding(
            model, size: component.mesh.bounds.extents,
            colour: [Float(r), Float(g), Float(b)], relativeTo: root,
            id: model.components[WorldSpriteIdentity.self]?.id ?? path, unlit: unlit))
      }
      for (index, child) in entity.children.enumerated() {
        visit(child, path: path + ".part\(index)")
      }
    }
    visit(group, path: group.name)
    return result
  }

  @MainActor final class Resources {
    let atlas: Atlas
    let meshes: [String: MeshResource]
    let materials: [String: UnlitMaterial]
    let facts: [SpriteTextureFacts]

    init(bundle: Bundle) async throws {
      guard let url = bundle.url(forResource: "house-sprites", withExtension: "json") else {
        throw SpriteAtlas.Failure.invalid("missing house sprite manifest")
      }
      atlas = try JSONDecoder().decode(Atlas.self, from: Data(contentsOf: url))
      try atlas.validate(
        snapshot: .init(version: 1, boxes: atlas.instances.map(\.box).sorted { $0.id < $1.id }))
      var textures: [TextureResource] = []
      var descriptions: [SpriteTextureFacts] = []
      for page in atlas.pages {
        guard
          let image = bundle.url(
            forResource: (page.file as NSString).deletingPathExtension,
            withExtension: "png")
        else { throw SpriteAtlas.Failure.invalid("missing house page") }
        let hash = SHA256.hash(data: try Data(contentsOf: image)).map { String(format: "%02x", $0) }
          .joined()
        try require(hash == page.sha256, "actual page SHA")
        let texture = try await TextureResource(
          contentsOf: image,
          options: .init(semantic: .color, compression: .none, mipmapsMode: .none))
        try require(
          texture.width == page.size[0] && texture.height == page.size[1]
            && texture.mipmapLevelCount == 1 && texture.depth == 1 && texture.arrayLength == 1
            && texture.textureType == .type2D
            && [MTLPixelFormat.rgba8Unorm, .rgba8Unorm_srgb, .bgra8Unorm, .bgra8Unorm_srgb]
              .contains(texture.pixelFormat),
          "loaded page dimensions/format")
        textures.append(texture)
        descriptions.append(
          .init(
            file: page.file, sha256: hash, width: texture.width,
            height: texture.height, depth: texture.depth, arrayLength: texture.arrayLength,
            mipmapLevelCount: texture.mipmapLevelCount,
            pixelFormat: String(describing: texture.pixelFormat),
            textureType: String(describing: texture.textureType),
            logicalTexelBytes: texture.width * texture.height * 4))
      }
      var built: [String: MeshResource] = [:]
      var painted: [String: UnlitMaterial] = [:]
      for frame in atlas.frames {
        let mesh = SpriteDepthMesh(
          boxes: [frame.box], camera: atlas.camera,
          pixelsPerMetre: atlas.pixelsPerMetre, pivot: frame.pivot,
          size: [frame.rect[2], frame.rect[3]])
        built[frame.id] = try mesh.resource(name: "house-sprite-depth." + frame.id)
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(textures[frame.page]))
        material.opacityThreshold = 0.5
        material.blending = .opaque
        material.readsDepth = true
        material.writesDepth = true
        material.faceCulling = .back
        let page = atlas.pages[frame.page]
        material.textureCoordinateTransform = .init(
          offset: [
            Float(frame.rect[0]) / Float(page.size[0]), Float(frame.rect[1]) / Float(page.size[1]),
          ],
          scale: [
            Float(frame.rect[2]) / Float(page.size[0]), Float(frame.rect[3]) / Float(page.size[1]),
          ])
        painted[frame.id] = material
      }
      meshes = built
      materials = painted
      facts = descriptions
    }

    func apply(to bindings: [Binding]) throws {
      try atlas.validate(snapshot: snapshot(bindings))
      try require(
        Set(bindings.map { ObjectIdentifier($0.entity) }).count == bindings.count,
        "each source model is registered once")
      let instances = Dictionary(uniqueKeysWithValues: atlas.instances.map { ($0.id, $0) })
      var prepared: [(ModelEntity, ModelEntity)] = []
      for binding in bindings {
        guard let instance = instances[binding.box.id], let mesh = meshes[instance.archetype],
          let material = materials[instance.archetype]
        else {
          throw SpriteAtlas.Failure.invalid("house sprite binding coverage")
        }
        let child = ModelEntity(mesh: mesh, materials: [material])
        child.name = binding.box.id + ".sprite"
        let q = binding.box.rotation
        child.orientation = simd_quatf(vector: [q[0], q[1], q[2], q[3]]).inverse
        prepared.append((binding.entity, child))
      }
      for (owner, child) in prepared {
        owner.model = nil
        owner.addChild(child)
      }
    }
  }

  private static var pending: Task<Resources, Error>?
  static func shared() async throws -> Resources {
    if let pending { return try await pending.value }
    let task = Task { try await Resources(bundle: .main) }
    pending = task
    do { return try await task.value } catch {
      pending = nil
      throw error
    }
  }
}
