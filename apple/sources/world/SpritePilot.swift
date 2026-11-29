import CryptoKit
import Foundation
import Metal
import RealityKit
import UIKit
import simd

struct SpriteTextureFacts: Codable, Sendable {
  let file: String
  let sha256: String
  let width: Int
  let height: Int
  let depth: Int
  let arrayLength: Int
  let mipmapLevelCount: Int
  let pixelFormat: String
  let textureType: String
  let logicalTexelBytes: Int?
}

#if DEBUG
  struct SpritePresentation: Encodable, Sendable {
    let renderer: String
    let enabled: Bool
    let activeEntity: String
    let cachedCardEntities: Int
    let enabledCardEntities: Int
    let calibration: Bool
    let frame: String
    let boundFrame: String
    let requestedClip: String
    let page: Int
    let pageHash: String
    let direction: Int
    let directionErrorDegrees: Float
    let sourcePoseTime: Float
    let selectedPoseTime: Float
    let phase: String?
    let selectedPhaseProgress: Float?
    let unsupported: [String]
    let uvOffset: [Float]
    let uvScale: [Float]
    let uvCorners: [[Float]]
    let uvDeterminant: Float
    let uvConvention =
      "RealityKit mesh top V=1; PNG atlas top-left; uvCorners are raw mesh plus material transform"
    let whiteSilhouette: Bool
    let textureSwizzle: [UInt]
    let ground: [Float]
    let markerWorld: [String: [Float]]
    let referenceWorld: [String: [Float]]
    let markerWorldError: [String: Float]
    let revision: Int
    let uniqueTextureResources: Int
    let textures: [SpriteTextureFacts]
    // The standard loaded RealityKit resource exposes format/mips, not allocation/residency.
    let measuredGPUAllocatedBytes: Int? = nil
    let measuredGPUResidentBytes: Int? = nil
    let gpuMemoryMeasurement = "unmeasured; logical texel bytes are not GPU allocation/residency"
    let hiddenReferenceSamplingRetained = true
  }
#endif

/// One actor. Image selection consumes the existing mannequin sample and rule phase.
@MainActor
final class SpritePilot {
  @MainActor
  final class Resources {
    let atlas: SpriteAtlas
    let textures: [TextureResource]
    let facts: [SpriteTextureFacts]
    let mesh: MeshResource
    #if DEBUG
      let reflectedMesh: MeshResource
    #endif
    let materials: [UnlitMaterial]
    let flashes: [UnlitMaterial]

    init(bundle: Bundle) async throws {
      atlas = try SpriteAtlas.load(bundle: bundle)
      var loaded: [TextureResource] = []
      var descriptions: [SpriteTextureFacts] = []
      var normal: [UnlitMaterial] = []
      var white: [UnlitMaterial] = []
      for page in atlas.pages {
        let name = (page.file as NSString).deletingPathExtension
        guard let url = bundle.url(forResource: name, withExtension: "png") else {
          throw SpriteAtlas.Failure.invalid("missing page \(page.file)")
        }
        let bytes = try Data(contentsOf: url)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard digest == page.sha256 else { throw SpriteAtlas.Failure.invalid("page hash") }
        let texture = try await TextureResource(
          contentsOf: url, withName: name,
          options: .init(semantic: .color, compression: .none, mipmapsMode: .none))
        guard texture.width == page.size[0], texture.height == page.size[1],
          texture.mipmapLevelCount == 1, texture.depth == 1, texture.arrayLength == 1,
          texture.textureType == .type2D
        else {
          throw SpriteAtlas.Failure.invalid("actual loaded texture shape/mips")
        }
        let rgba = [MTLPixelFormat.rgba8Unorm, .rgba8Unorm_srgb, .bgra8Unorm, .bgra8Unorm_srgb]
        guard rgba.contains(texture.pixelFormat) else {
          throw SpriteAtlas.Failure.invalid(
            "unexpected actual texture format \(texture.pixelFormat)")
        }
        descriptions.append(
          SpriteTextureFacts(
            file: page.file, sha256: digest,
            width: texture.width, height: texture.height, depth: texture.depth,
            arrayLength: texture.arrayLength, mipmapLevelCount: texture.mipmapLevelCount,
            pixelFormat: String(describing: texture.pixelFormat),
            textureType: String(describing: texture.textureType),
            logicalTexelBytes: texture.width * texture.height * 4))
        loaded.append(texture)
        normal.append(Self.material(texture: texture, whiteSilhouette: false))
        white.append(Self.material(texture: texture, whiteSilhouette: true))
      }
      textures = loaded
      facts = descriptions
      materials = normal
      flashes = white
      var descriptor = MeshDescriptor(name: "sprite-pilot.unit-card")
      descriptor.positions = .init([
        [-0.5, -0.5, 0], [0.5, -0.5, 0], [-0.5, 0.5, 0], [0.5, 0.5, 0],
      ])
      descriptor.normals = .init(Array(repeating: [0, 0, 1], count: 4))
      // Actual raster calibration establishes top V=1 for this RealityKit mesh path.
      // PNG rectangles remain top-left; public UV diagnostics retain their raw values.
      descriptor.textureCoordinates = .init([[0, 0], [1, 0], [0, 1], [1, 1]])
      descriptor.primitives = .triangles([0, 1, 2, 2, 1, 3])
      mesh = try MeshResource.generate(from: [descriptor])
      #if DEBUG
        // Deliberate calibration fault only. Keep reflection in public mesh UVs because
        // a material transform getter may decompose away a negative scale.
        descriptor.name = "sprite-pilot.reflected-uv-fault"
        descriptor.textureCoordinates = .init([[0, 1], [1, 1], [0, 0], [1, 0]])
        reflectedMesh = try MeshResource.generate(from: [descriptor])
      #endif
    }

    private static func material(texture: TextureResource, whiteSilhouette: Bool) -> UnlitMaterial {
      // Fresh material instances keep the normal and silhouette parameter blocks independent.
      // Both share the same loaded page; no duplicate image or white texture is allocated.
      var material = UnlitMaterial(applyPostProcessToneMap: false)
      var sampled = UnlitMaterial.Texture(texture)
      sampled.swizzle =
        whiteSilhouette
        ? .init(red: .one, green: .one, blue: .one, alpha: .alpha)
        : .init(red: .red, green: .green, blue: .blue, alpha: .alpha)
      material.color = .init(tint: .white, texture: sampled)
      material.opacityThreshold = 0.5
      material.blending = .opaque
      material.readsDepth = true
      material.writesDepth = true
      material.faceCulling = .back
      return material
    }
  }

  #if DEBUG
    enum Fault: String, Codable { case none, missing, flipped, stale }
  #endif
  private static var pending: Task<Resources, Error>?
  static func shared(bundle: Bundle = .main) async throws -> Resources {
    if let pending { return try await pending.value }
    let task = Task { @MainActor in try await Resources(bundle: bundle) }
    pending = task
    return try await task.value
  }

  let root = Entity()
  private let colourCard: ModelEntity
  private let whiteCard: ModelEntity
  private var activeWhite = false
  var card: ModelEntity { activeWhite ? whiteCard : colourCard }
  let resources: Resources
  var isEnabled: Bool { card.isEnabledInHierarchy }
  private(set) var unsupported: [String] = []
  #if DEBUG
    private(set) var presentation: SpritePresentation?
  #endif
  private(set) var revision = 0
  private var keys: [Bool: String] = [:]
  private var heading = SpriteHeading()
  #if DEBUG
    private var traceFolders: Set<URL> = []
  #endif
  private var localVisualBounds: [SIMD3<Float>] = []
  private var cachedVisualBounds: [Bool: [SIMD3<Float>]] = [:]
  #if DEBUG
    var overrideFrame: SpriteAtlas.Frame?
    var fault: Fault = .none
    var maskOnly = false
  #endif

  init(resources: Resources) {
    self.resources = resources
    colourCard = ModelEntity(mesh: resources.mesh, materials: [resources.materials[0]])
    whiteCard = ModelEntity(mesh: resources.mesh, materials: [resources.flashes[0]])
    root.name = "hero.sprite-pilot"
    colourCard.name = "hero.sprite-pilot.card"
    whiteCard.name = "hero.sprite-pilot.silhouette"
    whiteCard.isEnabled = false
    root.addChild(colourCard)
    root.addChild(whiteCard)
  }

  func reset() {
    keys.removeAll(keepingCapacity: true)
    cachedVisualBounds.removeAll(keepingCapacity: true)
    activeWhite = false
    root.isEnabled = true
    colourCard.isEnabled = true
    whiteCard.isEnabled = false
    unsupported = []
    localVisualBounds = []
    heading = SpriteHeading()
    #if DEBUG
      presentation = nil
      overrideFrame = nil
      fault = .none
      maskOnly = false
    #endif
  }

  func present(
    fighter: DuelFighter, clip: String, time: Float,
    reference: [String: SIMD3<Float>], relativeTo owner: Entity
  ) {
    let atlas = resources.atlas
    var picked = atlas.select(
      fighter: fighter, clip: clip, time: time,
      sourceDuration: MannequinLibrary.shared.clips[clip]?.duration)
    #if DEBUG
      let selectHeading = overrideFrame == nil
    #else
      let selectHeading = true
    #endif
    if selectHeading {
      let direction = heading.select(yaw: fighter.yaw, atlas: atlas)
      picked = .init(
        frame: atlas.frame(
          clip: picked.frame.clip, direction: direction,
          sample: picked.frame.sample), requestedClip: picked.requestedClip,
        sourcePoseTime: picked.sourcePoseTime, phase: picked.phase,
        phaseProgress: picked.phaseProgress, reasons: picked.reasons)
    }
    unsupported = picked.reasons
    #if DEBUG
      let requested = overrideFrame ?? picked.frame
      let actual =
        fault == .stale
        ? atlas.frame(clip: "idle", direction: requested.direction, sample: 0) : requested
      let flash = fighter.hitFlash > 0 || maskOnly
      let missing = fault == .missing
    #else
      let actual = picked.frame
      let flash = fighter.hitFlash > 0
    #endif
    let changedEntity = activeWhite != flash
    activeWhite = flash
    #if DEBUG
      let nextKey = "\(actual.id):\(flash):\(fault.rawValue)"
    #else
      let nextKey = "\(actual.id):\(flash)"
    #endif
    root.orientation = simd_quatf(
      angle: atlas.camera.yawDegrees * .pi / 180 - fighter.yaw, axis: [0, 1, 0])
    #if DEBUG
      colourCard.isEnabled = !flash && !missing
      whiteCard.isEnabled = flash && !missing
    #else
      colourCard.isEnabled = !flash
      whiteCard.isEnabled = flash
    #endif
    if keys[flash] != nextKey {
      let page = atlas.pages[actual.page]
      let r = actual.rect
      let width = Float(r[2]) / atlas.pixelsPerMetre
      let height = Float(r[3]) / atlas.pixelsPerMetre / cos(atlas.camera.pitchDegrees * .pi / 180)
      card.scale = [width, height, 1]
      card.position = [
        (Float(r[2]) / 2 - actual.pivot[0]) / atlas.pixelsPerMetre,
        (actual.pivot[1] - Float(r[3]) / 2) / atlas.pixelsPerMetre
          / cos(atlas.camera.pitchDegrees * .pi / 180), 0,
      ]
      var material = flash ? resources.flashes[actual.page] : resources.materials[actual.page]
      let scale = SIMD2<Float>(
        Float(r[2]) / Float(page.size[0]), Float(r[3]) / Float(page.size[1]))
      let offset = SIMD2<Float>(
        Float(r[0]) / Float(page.size[0]), Float(r[1]) / Float(page.size[1]))
      material.textureCoordinateTransform = .init(offset: offset, scale: scale)
      #if DEBUG
        let mesh = fault == .flipped ? resources.reflectedMesh : resources.mesh
      #else
        let mesh = resources.mesh
      #endif
      // Each cached entity keeps one swizzle kind for its entire lifetime. The renderer
      // retained a white binding when one entity switched back to RGB in actual captures.
      card.model = ModelComponent(mesh: mesh, materials: [material])
      let b = actual.alphaBounds
      #if DEBUG
        let top = fault == .flipped ? r[3] - b[3] : b[1]
        let bottom = fault == .flipped ? r[3] - b[1] : b[3]
      #else
        let top = b[1]
        let bottom = b[3]
      #endif
      localVisualBounds = [
        [Float(b[0]), Float(top)], [Float(b[2]), Float(top)],
        [Float(b[0]), Float(bottom)], [Float(b[2]), Float(bottom)],
      ].map {
        SIMD3<Float>($0[0] / Float(r[2]) - 0.5, 0.5 - $0[1] / Float(r[3]), 0)
      }
      cachedVisualBounds[flash] = localVisualBounds
      keys[flash] = nextKey
      revision += 1
    } else if changedEntity {
      revision += 1
    }
    localVisualBounds = cachedVisualBounds[flash] ?? []
    #if DEBUG
      // Keep the selected-frame diagnostics independent from the actual binding/fault state.
      let material = card.model!.materials[0] as! UnlitMaterial
      let uv = material.textureCoordinateTransform
      let corners = actualUVCorners(material: material)
      let across = corners[1] - corners[0]
      let down = corners[2] - corners[0]
      let determinant = across.x * down.y - across.y * down.x
      guard let sampledTexture = material.color.texture,
        let boundPage = resources.textures.firstIndex(where: { $0 === sampledTexture.resource })
      else {
        preconditionFailure("The actual sprite material has no checked page binding")
      }
      let points = requested.projectedLandmarks.mapValues {
        pixelWorld($0, frame: requested, relativeTo: owner)
      }
      let swizzle = sampledTexture.swizzle
      var errors: [String: Float] = [:]
      for (name, point) in points {
        if let target = reference[name] { errors[name] = simd_distance(point, target) }
      }
      presentation = SpritePresentation(
        renderer: "sprite-pilot", enabled: card.isEnabledInHierarchy,
        activeEntity: card.name, cachedCardEntities: 2,
        enabledCardEntities: [colourCard, whiteCard].filter(\.isEnabledInHierarchy).count,
        calibration: overrideFrame != nil, frame: requested.id, boundFrame: actual.id,
        requestedClip: picked.requestedClip,
        page: boundPage, pageHash: atlas.pages[boundPage].sha256,
        direction: requested.direction,
        directionErrorDegrees: SpriteAtlas.angle(fighter.yaw - requested.yawDegrees * .pi / 180)
          * 180 / .pi,
        sourcePoseTime: time, selectedPoseTime: requested.poseTime,
        phase: picked.phase, selectedPhaseProgress: picked.phaseProgress,
        unsupported: overrideFrame == nil ? picked.reasons : [],
        uvOffset: [uv.offset.x, uv.offset.y], uvScale: [uv.scale.x, uv.scale.y],
        uvCorners: corners.map { [$0.x, $0.y] }, uvDeterminant: determinant,
        whiteSilhouette: flash,
        textureSwizzle: [swizzle.red, swizzle.green, swizzle.blue, swizzle.alpha].map {
          UInt($0.rawValue)
        },
        ground: Self.array(root.convert(position: .zero, to: owner)),
        markerWorld: points.mapValues(Self.array), referenceWorld: reference.mapValues(Self.array),
        markerWorldError: overrideFrame == nil ? errors : [:], revision: revision,
        uniqueTextureResources: Set(resources.textures.map(ObjectIdentifier.init)).count,
        textures: resources.facts)
    #endif
  }

  #if DEBUG
    private func actualUVCorners(material: UnlitMaterial) -> [SIMD2<Float>] {
      guard let part = card.model?.mesh.contents.models.first?.parts.first,
        let coordinates = part.textureCoordinates
      else {
        preconditionFailure("The actual sprite mesh has no UV data")
      }
      let positions = part.positions.elements
      let uvs = coordinates.elements
      let corners: [SIMD3<Float>] = [
        [-0.5, 0.5, 0], [0.5, 0.5, 0], [-0.5, -0.5, 0], [0.5, -0.5, 0],
      ]
      let transform = material.textureCoordinateTransform
      return corners.map { corner in
        guard let index = positions.firstIndex(where: { simd_distance($0, corner) < 0.00001 }),
          uvs.indices.contains(index)
        else { preconditionFailure("The actual sprite quad is invalid") }
        let scaled = uvs[index] * transform.scale
        let c = cos(transform.rotation)
        let s = sin(transform.rotation)
        return transform.offset + SIMD2(c * scaled.x - s * scaled.y, s * scaled.x + c * scaled.y)
      }
    }

    func pixelWorld(_ pixel: [Float], frame: SpriteAtlas.Frame, relativeTo owner: Entity) -> SIMD3<
      Float
    > {
      card.convert(
        position: [
          pixel[0] / Float(frame.rect[2]) - 0.5,
          0.5 - pixel[1] / Float(frame.rect[3]), 0,
        ], to: owner)
    }
  #endif

  func visualPoints(relativeTo owner: Entity) -> [SIMD3<Float>] {
    guard card.isEnabledInHierarchy else { return [] }
    return localVisualBounds.map { card.convert(position: $0, to: owner) }
  }

  #if DEBUG
    func recordTrace(
      folder: URL, seconds: Float, projection: CameraProjection,
      viewport: [Float], displayScale: Float
    ) throws {
      guard let presentation else { return }
      let url = folder.appendingPathComponent("sprite-trace.jsonl")
      if !traceFolders.contains(folder) {
        let facts = try JSONSerialization.jsonObject(with: JSONEncoder().encode(resources.facts))
        let header: [String: Any] = [
          "record": "resources", "renderer": "sprite-pilot",
          "textures": facts,
          "uniqueTextureResources": Set(resources.textures.map(ObjectIdentifier.init)).count,
          "gpuMemoryMeasurement": "unmeasured",
          "hiddenReferenceGripGate": "reference-only; unchanged",
          "hiddenReferenceSamplingRetained": true,
        ]
        var data = try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys])
        data.append(10)
        try data.write(to: url, options: .atomic)
        traceFolders.insert(folder)
      }
      var record =
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(presentation)) as! [String: Any]
      record.removeValue(forKey: "textures")
      record["record"] = "frame"
      record["seconds"] = seconds
      record["camera"] = [
        "eye": Self.array(projection.eye), "target": Self.array(projection.target),
        "orthographicHeight": projection.orthographicHeight ?? 0, "viewportRectPoints": viewport,
        "displayScale": displayScale, "viewportAspect": projection.aspect,
      ]
      var pixelErrors: [String: Float] = [:]
      if viewport.count == 4, viewport[2] > 0, viewport[3] > 0 {
        let pixels = SIMD2<Float>(viewport[2], viewport[3]) * displayScale
        for (name, point) in presentation.markerWorld {
          guard let reference = presentation.referenceWorld[name],
            let a = projection.screen(ofWorld: SIMD3(point[0], point[1], point[2])),
            let b = projection.screen(ofWorld: SIMD3(reference[0], reference[1], reference[2]))
          else { continue }
          pixelErrors[name] = simd_length((a - b) * pixels)
        }
      }
      record["markerPixelError"] = pixelErrors
      var data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
      data.append(10)
      let handle = try FileHandle(forWritingTo: url)
      defer { try? handle.close() }
      try handle.seekToEnd()
      try handle.write(contentsOf: data)
    }

    static func array(_ vector: SIMD3<Float>) -> [Float] { [vector.x, vector.y, vector.z] }
  #endif
}
