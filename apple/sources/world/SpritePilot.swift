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
    let geometryMode: String
    let meshFrame: String
    let meshVertexCount: Int
    let meshTriangleCount: Int
    let meshSHA256: String
    let cachedDepthMeshes: Int
    let uvConvention =
      "Capture-projected mesh UVs; raw top V=1; mesh report includes actual mapped coordinates"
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
    let appearance: SpriteAtlas.Appearance
    let textures: [TextureResource]
    let facts: [SpriteTextureFacts]
    let meshes: [String: MeshResource]
    let visualBounds: [String: [SIMD3<Float>]]
    #if DEBUG
      let flatMesh: MeshResource
      private(set) var meshFrames: [ObjectIdentifier: String] = [:]
      private var reflectedMeshes: [String: MeshResource] = [:]
      private var readbacks: [ObjectIdentifier: SpriteMeshBuffers] = [:]
    #endif
    let materials: [UnlitMaterial]
    let flashes: [UnlitMaterial]

    init(bundle: Bundle, appearance: SpriteAtlas.Appearance = .hero) async throws {
      self.appearance = appearance
      atlas = try SpriteAtlas.load(bundle: bundle, appearance: appearance)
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
      var depthMeshes: [String: MeshResource] = [:]
      var bounds: [String: [SIMD3<Float>]] = [:]
      for frame in atlas.frames {
        let geometry = SpriteDepthMesh(frame: frame, atlas: atlas)
        let resource = try geometry.resource(name: appearance.manifestName + ".depth." + frame.id)
        var seen: Set<SIMD3<Float>> = []
        bounds[frame.id] = geometry.positions.filter { seen.insert($0).inserted }
        depthMeshes[frame.id] = resource
        #if DEBUG
          meshFrames[ObjectIdentifier(resource)] = frame.id
        #endif
      }
      meshes = depthMeshes
      visualBounds = bounds
      #if DEBUG
        var descriptor = MeshDescriptor(name: "sprite-pilot.flat-depth-control")
        descriptor.positions = .init([
          [-0.5, -0.5, 0], [0.5, -0.5, 0], [-0.5, 0.5, 0], [0.5, 0.5, 0],
        ])
        descriptor.normals = .init(Array(repeating: [0, 0, 1], count: 4))
        descriptor.textureCoordinates = .init([[0, 0], [1, 0], [0, 1], [1, 1]])
        descriptor.primitives = .triangles([0, 1, 2, 2, 1, 3])
        flatMesh = try MeshResource.generate(from: [descriptor])
        meshFrames[ObjectIdentifier(flatMesh)] = "flat-control"
      #endif
    }

    #if DEBUG
      func reflectedMesh(frame: SpriteAtlas.Frame) -> MeshResource {
        if let existing = reflectedMeshes[frame.id] { return existing }
        do {
          let resource = try SpriteDepthMesh(frame: frame, atlas: atlas, reflected: true)
            .resource(name: "sprite-depth.reflected." + frame.id)
          reflectedMeshes[frame.id] = resource
          meshFrames[ObjectIdentifier(resource)] = frame.id
          return resource
        } catch {
          preconditionFailure("Unable to build the deliberate reflected-UV diagnostic: \(error)")
        }
      }

      func readback(_ resource: MeshResource) -> SpriteMeshBuffers {
        let key = ObjectIdentifier(resource)
        if let value = readbacks[key] { return value }
        let value = SpriteMeshBuffers(resource)
        readbacks[key] = value
        return value
      }
    #endif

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
    enum Fault: String, Codable { case none, missing, flipped, stale, flat }
  #endif
  private struct ResourceKey: Hashable {
    let bundle: URL
    let appearance: SpriteAtlas.Appearance
  }
  private static var pending: [ResourceKey: Task<Resources, Error>] = [:]
  static func shared(bundle: Bundle = .main, appearance: SpriteAtlas.Appearance = .hero)
    async throws
    -> Resources
  {
    let key = ResourceKey(bundle: bundle.bundleURL, appearance: appearance)
    if let task = pending[key] { return try await task.value }
    let task = Task { @MainActor in try await Resources(bundle: bundle, appearance: appearance) }
    pending[key] = task
    do { return try await task.value } catch {
      pending[key] = nil
      throw error
    }
  }

  let root = Entity()
  private let colourCard: ModelEntity
  private let whiteCard: ModelEntity
  private var tint = SIMD3<Float>(repeating: 1)
  private var activeWhite = false
  var card: ModelEntity { activeWhite ? whiteCard : colourCard }
  let resources: Resources
  var isEnabled: Bool { card.isEnabledInHierarchy }
  private(set) var unsupported: [String] = []
  #if DEBUG
    private(set) var presentation: SpritePresentation?
    private var presentedFighter: DuelFighter?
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

  init(resources: Resources, name: String? = nil) {
    self.resources = resources
    let initial = resources.meshes[resources.atlas.frames[0].id]!
    colourCard = ModelEntity(mesh: initial, materials: [resources.materials[0]])
    whiteCard = ModelEntity(mesh: initial, materials: [resources.flashes[0]])
    root.name = name ?? (resources.appearance == .hero ? "hero" : "sentry") + ".sprite-pilot"
    colourCard.name = root.name + ".card"
    whiteCard.name = root.name + ".silhouette"
    whiteCard.isEnabled = false
    root.addChild(colourCard)
    root.addChild(whiteCard)
  }

  func setTint(_ value: SIMD3<Float>) {
    guard value != tint else { return }
    tint = value
    guard var model = colourCard.model, var material = model.materials.first as? UnlitMaterial
    else { return }
    material.color.tint = UIColor(
      red: CGFloat(value.x), green: CGFloat(value.y), blue: CGFloat(value.z), alpha: 1)
    model.materials = [material]
    colourCard.model = model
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
      presentedFighter = nil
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
    #if DEBUG
      let flat = fault == .flat
      root.orientation = simd_quatf(
        angle: (flat ? atlas.camera.yawDegrees * .pi / 180 : 0) - fighter.yaw, axis: [0, 1, 0])
    #else
      root.orientation = simd_quatf(angle: -fighter.yaw, axis: [0, 1, 0])
    #endif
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
      card.scale = SIMD3<Float>(repeating: 1)
      card.position = .zero
      #if DEBUG
        if flat {
          let pitchScale = cos(atlas.camera.pitchDegrees * .pi / 180)
          card.scale = [
            Float(r[2]) / atlas.pixelsPerMetre, Float(r[3]) / atlas.pixelsPerMetre / pitchScale, 1,
          ]
          card.position = [
            (Float(r[2]) / 2 - actual.pivot[0]) / atlas.pixelsPerMetre,
            (actual.pivot[1] - Float(r[3]) / 2) / atlas.pixelsPerMetre / pitchScale, 0,
          ]
        }
      #endif
      var material = flash ? resources.flashes[actual.page] : resources.materials[actual.page]
      if !flash {
        material.color.tint = UIColor(
          red: CGFloat(tint.x), green: CGFloat(tint.y), blue: CGFloat(tint.z), alpha: 1)
      }
      let scale = SIMD2<Float>(
        Float(r[2]) / Float(page.size[0]), Float(r[3]) / Float(page.size[1]))
      let offset = SIMD2<Float>(
        Float(r[0]) / Float(page.size[0]), Float(r[1]) / Float(page.size[1]))
      material.textureCoordinateTransform = .init(offset: offset, scale: scale)
      #if DEBUG
        let mesh =
          flat
          ? resources.flatMesh
          : fault == .flipped
            ? resources.reflectedMesh(frame: actual) : resources.meshes[actual.id]!
      #else
        let mesh = resources.meshes[actual.id]!
      #endif
      // Each cached entity keeps one swizzle kind for its entire lifetime. The renderer
      // retained a white binding when one entity switched back to RGB in actual captures.
      card.model = ModelComponent(mesh: mesh, materials: [material])
      #if DEBUG
        if flat {
          let b = actual.alphaBounds
          localVisualBounds = [
            [Float(b[0]), Float(b[1])], [Float(b[2]), Float(b[1])],
            [Float(b[0]), Float(b[3])], [Float(b[2]), Float(b[3])],
          ].map { SIMD3<Float>($0[0] / Float(r[2]) - 0.5, 0.5 - $0[1] / Float(r[3]), 0) }
        } else {
          localVisualBounds = resources.readback(mesh).positions
        }
      #else
        // All captured corners participate, including portions in front of the actor origin.
        localVisualBounds = resources.visualBounds[actual.id]!
      #endif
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
      let boundMesh = card.model!.mesh
      let geometry = resources.readback(boundMesh)
      let meshFrame = resources.meshFrames[ObjectIdentifier(boundMesh)] ?? "unrecognized"
      guard let sampledTexture = material.color.texture,
        let boundPage = resources.textures.firstIndex(where: { $0 === sampledTexture.resource })
      else {
        preconditionFailure("The actual sprite material has no checked page binding")
      }
      let points: [String: SIMD3<Float>]
      if flat {
        points = requested.projectedLandmarks.mapValues {
          card.convert(
            position: [
              $0[0] / Float(requested.rect[2]) - 0.5, 0.5 - $0[1] / Float(requested.rect[3]), 0,
            ], to: owner)
        }
      } else {
        points = requested.landmarks.mapValues {
          root.convert(position: SIMD3($0[0], $0[1], $0[2]), to: owner)
        }
      }
      let swizzle = sampledTexture.swizzle
      var errors: [String: Float] = [:]
      for (name, point) in points {
        if let target = reference[name] { errors[name] = simd_distance(point, target) }
      }
      presentation = SpritePresentation(
        renderer: "scene-sprites", enabled: card.isEnabledInHierarchy,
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
        geometryMode: flat ? "flat-card-control" : "depth-mesh", meshFrame: meshFrame,
        meshVertexCount: geometry.positions.count, meshTriangleCount: geometry.indices.count / 3,
        meshSHA256: geometry.sha256, cachedDepthMeshes: resources.meshes.count,
        whiteSilhouette: flash,
        textureSwizzle: [swizzle.red, swizzle.green, swizzle.blue, swizzle.alpha].map {
          UInt($0.rawValue)
        },
        ground: Self.array(root.convert(position: .zero, to: owner)),
        markerWorld: points.mapValues(Self.array), referenceWorld: reference.mapValues(Self.array),
        markerWorldError: overrideFrame == nil ? errors : [:], revision: revision,
        uniqueTextureResources: Set(resources.textures.map(ObjectIdentifier.init)).count,
        textures: resources.facts)
      presentedFighter = fighter
    #endif
  }

  #if DEBUG
    /// Verify live bindings against current rule/pose inputs, rather than trusting a stale trace.
    func validatesPresentation(
      fighter: DuelFighter, clip: String, time: Float, relativeTo owner: Entity
    ) -> Bool {
      guard presentedFighter == fighter, let presentation,
        presentation.requestedClip == clip && presentation.sourcePoseTime == time,
        !presentation.calibration && isEnabled,
        [colourCard, whiteCard].filter(\.isEnabledInHierarchy).count == 1,
        let direction = heading.direction,
        abs(
          SpriteAtlas.angle(fighter.yaw - resources.atlas.directionsDegrees[direction] * .pi / 180))
          <= (22.5 + SpriteHeading.retentionDegrees) * .pi / 180 + 0.000001
      else { return false }
      let selection = resources.atlas.select(
        fighter: fighter, clip: clip, time: time,
        sourceDuration: MannequinLibrary.shared.clips[clip]?.duration)
      let expected = resources.atlas.frame(
        clip: selection.frame.clip, direction: direction, sample: selection.frame.sample)
      let page = resources.atlas.pages[expected.page]
      guard presentation.frame == expected.id && presentation.boundFrame == expected.id,
        presentation.meshFrame == expected.id && presentation.geometryMode == "depth-mesh",
        presentation.page == expected.page && presentation.pageHash == page.sha256,
        presentation.phase == selection.phase
          && presentation.selectedPhaseProgress == selection.phaseProgress,
        let model = card.model, model.mesh === resources.meshes[expected.id],
        let material = model.materials.first as? UnlitMaterial,
        let texture = material.color.texture,
        texture.resource === resources.textures[expected.page]
      else { return false }
      let flash = fighter.hitFlash > 0
      let swizzle = texture.swizzle
      let uv = material.textureCoordinateTransform
      let offset = SIMD2<Float>(
        Float(expected.rect[0]) / Float(page.size[0]), Float(expected.rect[1]) / Float(page.size[1])
      )
      let scale = SIMD2<Float>(
        Float(expected.rect[2]) / Float(page.size[0]), Float(expected.rect[3]) / Float(page.size[1])
      )
      let ground = SIMD3<Float>(
        fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y)
      return presentation.whiteSilhouette == flash
        && swizzle.red == (flash ? .one : .red) && swizzle.green == (flash ? .one : .green)
        && swizzle.blue == (flash ? .one : .blue) && swizzle.alpha == .alpha
        && uv.offset == offset && uv.scale == scale && uv.rotation == 0
        && simd_distance(root.position(relativeTo: owner), ground) < 0.00001
    }

    /// Read the actual bound resource at capture time, independently of requested-frame metadata.
    func meshReport(relativeTo owner: Entity) -> SpriteMeshReport {
      guard let model = card.model, let material = model.materials[0] as? UnlitMaterial else {
        preconditionFailure("The actual sprite model/material is unavailable")
      }
      let payload = SpriteMeshBuffers(model.mesh)
      let transform = material.textureCoordinateTransform
      let mapped = payload.uvs.map { uv in
        let p = uv * transform.scale
        return transform.offset
          + SIMD2<Float>(
            cos(transform.rotation) * p.x - sin(transform.rotation) * p.y,
            sin(transform.rotation) * p.x + cos(transform.rotation) * p.y)
      }
      return SpriteMeshReport(
        positions: payload.positions.map(Self.array), rawUVs: payload.uvs.map { [$0.x, $0.y] },
        mappedUVs: mapped.map { [$0.x, $0.y] }, indices: payload.indices,
        worldPositions: payload.positions.map { Self.array(card.convert(position: $0, to: owner)) },
        sha256: payload.sha256)
    }
  #endif

  func visualPoints(relativeTo owner: Entity, includingHidden: Bool = false) -> [SIMD3<Float>] {
    guard includingHidden || card.isEnabledInHierarchy else { return [] }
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
          "record": "resources", "renderer": "scene-sprites",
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
