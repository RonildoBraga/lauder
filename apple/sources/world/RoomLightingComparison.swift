#if DEBUG
  import CryptoKit
  import Foundation
  import Metal
  import RealityKit
  import UIKit
  import simd

  /// One exported visual study. It is deliberately separate from playable level data and rules.
  struct RoomLightingDefinition: Decodable, Sendable {
    struct Camera: Decodable, Sendable {
      let target: [Float]
      let span: Float
      let pitch: Float
      let yaw: Float
      let nativeExposure: Float
    }
    struct Actor: Decodable, Sendable {
      let position: [Float]
      let direction: Int
    }
    struct Mesh: Decodable, Sendable {
      let id: String
      let positions: [[Float]]
      let normals: [[Float]]
      let uvs: [[Float]]
      let indices: [UInt32]
      let colour: [Float]
      let roughness: Float
      let metallic: Float
      let visible: Bool
    }
    struct Light: Decodable, Sendable {
      struct Shadow: Decodable, Sendable {
        let enabled: Bool
        let lightSize: Float
      }
      let id: String
      let type: String
      let position: [Float]
      let target: [Float]
      let colour: [Float]
      let intensity: Float
      let radius: Float
      let innerAngleDegrees: Float
      let outerAngleDegrees: Float
      let blenderEnergyWatts: Float
      let shadow: Shadow
    }
    struct Indirect: Decodable, Sendable {
      let file: String
      let size: [Int]
      let format: String
      let origin: String
      let colourSpace: String
      let uvOrigin: String
      let radianceBakedColorIncluded: Bool
      let bytes: Int
      let sha256: String
    }
    let version: Int
    let id: String
    let camera: Camera
    let actor: Actor
    let meshes: [Mesh]
    let lights: [Light]
    let indirect: Indirect

    static func load(bundle: Bundle = .main) throws -> Self {
      guard let url = bundle.url(forResource: "room-comparison", withExtension: "json")
      else {
        throw SpriteAtlas.Failure.invalid("missing room-lighting comparison")
      }
      let result = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
      try result.validate()
      return result
    }

    func validate() throws {
      func vector(_ values: [Float], _ count: Int = 3) -> Bool {
        values.count == count && values.allSatisfy { $0.isFinite && abs($0) <= 100 }
      }
      func colour(_ values: [Float]) -> Bool {
        vector(values) && values.allSatisfy { (0...1).contains($0) }
      }
      try require(version == 1 && id == "room-lighting-comparison", "definition identity")
      try require(
        vector(camera.target) && camera.pitch == 35 && camera.yaw == 45
          && camera.span == 9 && camera.nativeExposure.isFinite
          && (0...4).contains(camera.nativeExposure), "camera")
      try require(vector(actor.position) && (0..<8).contains(actor.direction), "actor pose")
      try require(
        !meshes.isEmpty && meshes.count <= 64 && Set(meshes.map(\.id)).count == meshes.count,
        "mesh membership")
      for mesh in meshes {
        try require(
          !mesh.id.isEmpty && mesh.positions.count >= 3 && mesh.positions.count <= 100_000
            && mesh.normals.count == mesh.positions.count && mesh.uvs.count == mesh.positions.count,
          "mesh buffers")
        try require(
          mesh.positions.allSatisfy { vector($0) }
            && mesh.normals.allSatisfy {
              vector($0) && abs(simd_length(SIMD3($0[0], $0[1], $0[2])) - 1) < 0.001
            }
            && mesh.uvs.allSatisfy { vector($0, 2) && $0.allSatisfy { (0...1).contains($0) } },
          "finite geometry/UVs")
        try require(
          !mesh.indices.isEmpty && mesh.indices.count <= 600_000 && mesh.indices.count % 3 == 0
            && mesh.indices.allSatisfy { $0 < UInt32(mesh.positions.count) }, "mesh triangles")
        try require(
          colour(mesh.colour) && mesh.roughness.isFinite && (0...1).contains(mesh.roughness)
            && mesh.metallic.isFinite && (0...1).contains(mesh.metallic), "surface material")
      }
      try require(
        !lights.isEmpty && lights.count <= 2 && Set(lights.map(\.id)).count == lights.count,
        "bounded light membership")
      for light in lights {
        try require(
          !light.id.isEmpty && light.type == "spot" && vector(light.position)
            && vector(light.target) && light.position != light.target && colour(light.colour),
          "source spotlight")
        try require(
          light.intensity.isFinite && (1...40_000).contains(light.intensity)
            && light.radius.isFinite && (0.1...15).contains(light.radius)
            && light.blenderEnergyWatts.isFinite && light.blenderEnergyWatts > 0,
          "source light calibration")
        try require(
          light.innerAngleDegrees.isFinite && light.outerAngleDegrees.isFinite
            && light.innerAngleDegrees >= 0 && light.innerAngleDegrees < light.outerAngleDegrees
            && light.outerAngleDegrees <= 170 && light.shadow.lightSize.isFinite
            && (0...0.5).contains(light.shadow.lightSize), "source cone/shadow")
      }
      try require(
        indirect.file == "room-comparison-indirect.rgba16f" && indirect.size == [512, 512]
          && indirect.format == "rgba16Float" && indirect.origin == "top-left"
          && indirect.colourSpace == "scene-linear" && indirect.uvOrigin == "bottom-left"
          && indirect.radianceBakedColorIncluded && indirect.bytes == 2_097_152
          && indirect.sha256.count == 64 && indirect.sha256.allSatisfy(\.isHexDigit),
        "bounded indirect-radiance map")
    }

    private func require(_ condition: Bool, _ reason: String) throws {
      if !condition { throw SpriteAtlas.Failure.invalid("room comparison: " + reason) }
    }
  }

  /// Matched static sprite/3D controls with actual source lights, shadow maps and offline indirect colour.
  @MainActor
  final class RoomLightingComparison {
    static let views: Set<String> = [
      "mesh", "sprite", "mesh-direct", "sprite-direct", "mesh-no-shadows", "sprite-no-shadows",
    ]
    let root = Entity()
    let definition: RoomLightingDefinition
    var label: String {
      let description =
        "Room lighting · \(view.hasPrefix("sprite") ? "idle sprite" : "matched 3D pose")"
        + " · \(indirectEnabled ? "Cycles indirect + direct light" : "direct light only")"
        + (view.hasSuffix("-no-shadows") ? " · shadows off" : " · shadow-map control")
        + "\nStatic visual comparison · movement disabled"
      #if targetEnvironment(simulator)
        return description + " · Simulator lighting diagnostic"
      #else
        return description
      #endif
    }
    private let view: String
    private let token: String
    private let indirectEnabled: Bool
    private let map: TextureResource
    private let imageLight = Entity()
    private var surfaces: [ModelEntity] = []
    private var lights: [SpotLight] = []
    private var actorParts: [ModelEntity] = []
    private var frames = 0

    init(
      view: String, token: String, stage: DuelStage, camera: WorldCamera, owner: Entity,
      bundle: Bundle = .main
    ) async throws {
      guard Self.views.contains(view) else { throw SpriteAtlas.Failure.invalid("room view") }
      self.view = view
      self.token = token
      indirectEnabled = !view.hasSuffix("-direct")
      definition = try RoomLightingDefinition.load(bundle: bundle)
      map = try await Self.loadIndirect(definition.indirect, bundle: bundle)
      root.name = "room-lighting-comparison"
      root.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0))
      // Probe weighting does not replace RealityView's default image-based light.
      imageLight.name = "room-comparison.image-light.none"
      imageLight.components.set(ImageBasedLightComponent(source: .none))
      root.addChild(imageLight)
      try buildRoom()
      buildLights()
      try await buildActor(bundle: bundle)
      camera.setExposure(definition.camera.nativeExposure)
      let target = definition.camera.target
      camera.reset(
        hero: [target[0], target[2]], enemy: [target[0], target[2]], isFocused: false,
        heroElevation: target[1] - 0.85, enemyElevation: target[1] - 0.85)
      stage.root.isEnabled = false
      owner.addChild(root)
    }

    static func validateIndirect(_ data: Data, definition: RoomLightingDefinition.Indirect) throws {
      guard data.count == definition.bytes else {
        throw SpriteAtlas.Failure.invalid("room indirect byte count")
      }
      let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      guard hash == definition.sha256 else {
        throw SpriteAtlas.Failure.invalid("room indirect hash")
      }
      let valid = data.withUnsafeBytes { raw in
        stride(from: 0, to: raw.count, by: 2).allSatisfy { offset in
          let bits = UInt16(
            littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
          let value = Float16(bitPattern: bits)
          return value.isFinite && value >= 0
        }
      }
      guard valid else {
        throw SpriteAtlas.Failure.invalid("room indirect nonfinite/negative value")
      }
    }

    private static func loadIndirect(
      _ definition: RoomLightingDefinition.Indirect, bundle: Bundle
    ) async throws -> TextureResource {
      guard let url = bundle.url(forResource: "room-comparison-indirect", withExtension: "rgba16f"),
        let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue()
      else { throw SpriteAtlas.Failure.invalid("missing room indirect data or Metal device") }
      let data = try Data(contentsOf: url)
      try validateIndirect(data, definition: definition)
      let low = try LowLevelTexture(
        descriptor: .init(
          pixelFormat: .rgba16Float, width: definition.size[0], height: definition.size[1],
          textureUsage: [.shaderRead]))
      guard let command = queue.makeCommandBuffer(),
        let upload = data.withUnsafeBytes({
          device.makeBuffer(bytes: $0.baseAddress!, length: $0.count)
        }), let blit = command.makeBlitCommandEncoder()
      else { throw SpriteAtlas.Failure.invalid("room indirect upload allocation") }
      let destination = low.replace(using: command)
      blit.copy(
        from: upload, sourceOffset: 0, sourceBytesPerRow: definition.size[0] * 8,
        sourceBytesPerImage: data.count,
        sourceSize: .init(width: definition.size[0], height: definition.size[1], depth: 1),
        to: destination, destinationSlice: 0, destinationLevel: 0,
        destinationOrigin: .init(x: 0, y: 0, z: 0))
      blit.endEncoding()
      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        command.addCompletedHandler { _ in continuation.resume() }
        command.commit()
      }
      guard command.status == .completed else {
        throw SpriteAtlas.Failure.invalid("room indirect GPU upload failed")
      }
      let result = try await TextureResource(from: low)
      guard result.width == 512 && result.height == 512 && result.mipmapLevelCount == 1,
        result.textureType == .type2D
      else { throw SpriteAtlas.Failure.invalid("room indirect texture allocation") }
      return result
    }

    private static func colour(_ values: [Float]) -> UIColor {
      UIColor(
        red: CGFloat(values[0]), green: CGFloat(values[1]), blue: CGFloat(values[2]), alpha: 1)
    }

    private static func material(colour: [Float], roughness: Float, metallic: Float)
      -> PhysicallyBasedMaterial
    {
      var result = PhysicallyBasedMaterial()
      result.baseColor = .init(tint: Self.colour(colour))
      result.roughness = .init(floatLiteral: roughness)
      result.metallic = .init(floatLiteral: metallic)
      result.faceCulling = .back
      return result
    }

    private func buildRoom() throws {
      for value in definition.meshes {
        var mesh = MeshDescriptor(name: value.id)
        mesh.positions = .init(value.positions.map { SIMD3($0[0], $0[1], $0[2]) })
        mesh.normals = .init(value.normals.map { SIMD3($0[0], $0[1], $0[2]) })
        mesh.textureCoordinates = .init(value.uvs.map { SIMD2($0[0], $0[1]) })
        mesh.primitives = .triangles(value.indices)
        var material = Self.material(
          colour: value.colour, roughness: value.roughness, metallic: value.metallic)
        if indirectEnabled {
          // The bake already includes receiver albedo; add its reflected radiance exactly once.
          material.emissiveColor = .init(texture: .init(map))
          material.emissiveIntensity = 1
        }
        let surface = ModelEntity(
          mesh: try MeshResource.generate(from: [mesh]), materials: [material])
        surface.name = value.id
        surface.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
        surface.isEnabled = value.visible
        root.addChild(surface)
        surfaces.append(surface)
      }
    }

    private func buildLights() {
      for value in definition.lights {
        let light = SpotLight()
        light.name = value.id
        light.light.color = Self.colour(value.colour)
        light.light.intensity = value.intensity
        light.light.attenuationRadius = value.radius
        light.light.innerAngleInDegrees = value.innerAngleDegrees
        light.light.outerAngleInDegrees = value.outerAngleDegrees
        light.look(
          at: [value.target[0], value.target[1], value.target[2]],
          from: [value.position[0], value.position[1], value.position[2]], relativeTo: nil)
        if value.shadow.enabled && !view.hasSuffix("-no-shadows") {
          var shadow = SpotLightComponent.Shadow()
          shadow.quality = .medium
          shadow.lightSize = value.shadow.lightSize
          light.shadow = shadow
        } else {
          light.shadow = nil
        }
        root.addChild(light)
        lights.append(light)
      }
    }

    private func buildActor(bundle: Bundle) async throws {
      guard let url = bundle.url(forResource: "candle-pilot-atlas", withExtension: "json") else {
        throw SpriteAtlas.Failure.invalid(
          "room comparison requires the checked neutral idle control")
      }
      let atlas = try JSONDecoder().decode(CandlePilotAtlas.self, from: Data(contentsOf: url))
      try atlas.validate(bundle: bundle)
      guard
        let frame = atlas.actors["hero"]?.first(where: {
          $0.direction == definition.actor.direction
        })
      else { throw SpriteAtlas.Failure.invalid("room actor heading") }
      let actor = Entity()
      actor.name = "room-comparison.actor"
      actor.position = SIMD3(
        definition.actor.position[0], definition.actor.position[1], definition.actor.position[2])
      if view.hasPrefix("sprite") {
        guard let page = bundle.url(forResource: "candle-pilot-atlas-0", withExtension: "png")
        else {
          throw SpriteAtlas.Failure.invalid("room neutral control page")
        }
        let hash = SHA256.hash(data: try Data(contentsOf: page)).map { String(format: "%02x", $0) }
          .joined()
        guard hash == atlas.pages[0].sha256 else {
          throw SpriteAtlas.Failure.invalid("room neutral control hash")
        }
        let texture = try await TextureResource(
          contentsOf: page, options: .init(semantic: .color, compression: .none, mipmapsMode: .none)
        )
        let depth = SpriteDepthMesh(
          boxes: frame.boxes, camera: atlas.camera, pixelsPerMetre: atlas.pixelsPerMetre,
          pivot: frame.pivot, size: [frame.rect[2], frame.rect[3]])
        var material = Self.material(colour: [1, 1, 1], roughness: 1, metallic: 0)
        material.baseColor = .init(texture: .init(texture))
        material.opacityThreshold = 0.5
        material.blending = .opaque
        material.readsDepth = true
        material.writesDepth = true
        material.textureCoordinateTransform = .init(
          offset: [
            Float(frame.rect[0]) / Float(atlas.pages[0].size[0]),
            Float(frame.rect[1]) / Float(atlas.pages[0].size[1]),
          ],
          scale: [
            Float(frame.rect[2]) / Float(atlas.pages[0].size[0]),
            Float(frame.rect[3]) / Float(atlas.pages[0].size[1]),
          ])
        let model = ModelEntity(
          mesh: try depth.resource(name: "room.actor.depth"), materials: [material])
        model.name = "room.actor.sprite"
        model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
        actor.addChild(model)
        actorParts.append(model)
      } else {
        for box in frame.boxes {
          let model = ModelEntity(
            mesh: .generateBox(size: [box.size[0], box.size[1], box.size[2]]),
            materials: [Self.material(colour: box.colour, roughness: 1, metallic: 0)])
          model.name = "room.actor.mesh." + box.name
          model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
          model.position = [box.position[0], box.position[1], box.position[2]]
          model.orientation = simd_quatf(
            vector: SIMD4(box.rotation[0], box.rotation[1], box.rotation[2], box.rotation[3]))
          actor.addChild(model)
          actorParts.append(model)
        }
      }
      root.addChild(actor)
    }

    func tick(viewport: [Float], displayScale: Float, ruleClock: Float) {
      guard viewport.count == 4 && viewport[2] > 0 && viewport[3] > 0 else { return }
      frames += 1
      guard frames == 20 else { return }
      let metal = MTLCreateSystemDefaultDevice()
      #if targetEnvironment(simulator)
        let runtime = "iOS Simulator"
      #elseif targetEnvironment(macCatalyst)
        let runtime = "Mac Catalyst diagnostic"
      #else
        let runtime = "physical Apple device"
      #endif
      let report: [String: Any] = [
        "version": 1, "state": "ready", "token": token, "view": view, "label": label,
        "staticFixture": true, "ruleClock": ruleClock, "frames": frames,
        "viewportRectPoints": viewport, "displayScale": displayScale,
        "camera": [
          "target": definition.camera.target, "span": definition.camera.span,
          "pitch": definition.camera.pitch, "yaw": definition.camera.yaw,
          "nativeExposure": definition.camera.nativeExposure,
        ],
        "indirect": [
          "enabled": indirectEnabled, "sha256": definition.indirect.sha256,
          "bytes": definition.indirect.bytes,
          "materialPath": "PBR additive reflected-radiance colour",
          "actorReceivesBakedGI": false,
        ],
        "environmentWeight": root.components[EnvironmentLightingConfigurationComponent.self]?
          .environmentLightingWeight ?? -1,
        "imageBasedLight": [
          "source": "none", "receiverModels": surfaces.count + actorParts.count,
          "boundReceiverModels": (surfaces + actorParts).filter {
            $0.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === imageLight
          }.count,
          "modelProbeWeightOverrides": (surfaces + actorParts).compactMap {
            $0.components[EnvironmentLightingConfigurationComponent.self]?.environmentLightingWeight
          },
        ],
        "visibleRoomMeshes": surfaces.filter(\.isEnabledInHierarchy).count,
        "cutaway": [
          "method": "source-authored camera_hidden surfaces",
          "hiddenSurfacesRemainBakeOccluders": true,
          "hiddenSurfacesCastLiveDirectShadows": false,
        ],
        "actorMode": view.hasPrefix("sprite") ? "neutral-idle-sprite" : "matched-idle-boxes-3D",
        "actorParts": actorParts.count,
        "lights": lights.map { light in
          let shadow = light.components[SpotLightComponent.Shadow.self]
          return [
            "id": light.name, "intensity": light.light.intensity,
            "radius": light.light.attenuationRadius,
            "shadows": shadow != nil, "shadowLightSize": shadow?.lightSize ?? 0,
            "shadowQuality": shadow?.quality.rawValue ?? -1,
          ] as [String: Any]
        },
        "metal": [
          "name": metal?.name ?? "unavailable", "runtime": runtime,
          "supportsApple6": metal?.supportsFamily(.apple6) ?? false,
        ],
      ]
      let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("room-lighting-comparison.json")
      do {
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]).write(
          to: url, options: .atomic)
      } catch { assertionFailure("Could not write room comparison readiness: \(error)") }
    }
  }
#endif
