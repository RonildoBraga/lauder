import CryptoKit
import Foundation
import RealityKit
import UIKit
import simd

/// Lighting-only export of the same checked world. It never defines collision or room eligibility.
struct HouseLightingDefinition: Decodable, Sendable {
  enum Zone: String, Decodable, CaseIterable, Sendable {
    case outside, cellar, ground, upper
    var layer: RenderLayer {
      switch self {
      case .outside: RenderLayer("lauder.house-lighting.outside")
      case .cellar: RenderLayer("lauder.house-lighting.cellar")
      case .ground: RenderLayer("lauder.house-lighting.ground")
      case .upper: RenderLayer("lauder.house-lighting.upper")
      }
    }
    init(_ level: DungeonLayout.Level) {
      switch level {
      case .cellar: self = .cellar
      case .ground: self = .ground
      case .upper: self = .upper
      }
    }
  }
  struct Camera: Decodable, Sendable { let nativeExposure: Float }
  struct Part: Decodable, Sendable {
    let id: String
    let ownerScope: String
    let ownerNodeID: String
    let zone: Zone
    let positions: [[Float]]
    let normals: [[Float]]
    let uvs: [[Float]]
    let indices: [UInt32]
    let colour: [Float]
    let roughness: Float
    let metallic: Float
    let indirect: Bool
    let physical: Bool
    let worldMatrix: [[Float]]
    var ownerKey: String { ownerScope + ":" + ownerNodeID }
  }
  struct Light: Decodable, Sendable {
    struct Shadow: Decodable, Sendable {
      let enabled: Bool
      let lightSize: Float
    }
    let id: String
    let zone: Zone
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
  let version: Int
  let id: String
  let worldSHA256: String
  let camera: Camera
  let atlas: BakedIndirectTexture.Definition
  let parts: [Part]
  let lights: [Light]

  static func load(bundle: Bundle = .main) throws -> Self {
    guard let source = bundle.url(forResource: "house-lighting", withExtension: "json"),
      let world = bundle.url(forResource: "house-level", withExtension: "json")
    else { throw SpriteAtlas.Failure.invalid("missing house-lighting source") }
    let definition = try JSONDecoder().decode(Self.self, from: Data(contentsOf: source))
    try definition.validate(worldData: Data(contentsOf: world))
    return definition
  }

  func validate(worldData: Data) throws {
    func require(_ valid: Bool, _ reason: String) throws {
      if !valid { throw SpriteAtlas.Failure.invalid("house lighting: " + reason) }
    }
    func vector(_ values: [Float], count: Int = 3) -> Bool {
      values.count == count && values.allSatisfy { $0.isFinite && abs($0) <= 200 }
    }
    func colour(_ values: [Float]) -> Bool {
      vector(values) && values.allSatisfy { (0...1).contains($0) }
    }
    let hash = SHA256.hash(data: worldData).map { String(format: "%02x", $0) }.joined()
    try require(
      version == 1 && id == "house-lighting" && worldSHA256 == hash, "source identity/hash")
    try require(camera.nativeExposure == 2, "matched exposure")
    try atlas.validate(file: "house-indirect.rgba16f")
    let world = try WorldPresentationDefinition.load(data: worldData)
    let expected = Set(
      world.environment.nodes.filter { $0.box != nil && $0.box?.unlit != true }.map {
        "environment:" + $0.id
      }
        + world.stage.nodes.filter { $0.box != nil && $0.box?.unlit != true }.map {
          "stage:" + $0.id
        })
    try require(
      !parts.isEmpty && parts.count <= 2_000 && Set(parts.map(\.id)).count == parts.count,
      "bounded unique parts")
    try require(Set(parts.map(\.ownerKey)) == expected, "complete world owner coverage")
    for part in parts {
      try require(!part.id.isEmpty && expected.contains(part.ownerKey), "part owner")
      try require(
        part.positions.count >= 3 && part.positions.count <= 100_000
          && part.normals.count == part.positions.count && part.uvs.count == part.positions.count,
        "mesh buffers")
      try require(
        part.positions.allSatisfy { vector($0) }
          && part.normals.allSatisfy {
            vector($0) && abs(simd_length(SIMD3($0[0], $0[1], $0[2])) - 1) < 0.001
          }
          && part.uvs.allSatisfy {
            vector($0, count: 2) && $0.allSatisfy { (0...1).contains($0) }
          }, "finite geometry/UVs")
      try require(
        !part.indices.isEmpty && part.indices.count <= 600_000
          && part.indices.count % 3 == 0
          && part.indices.allSatisfy { $0 < UInt32(part.positions.count) }, "triangles")
      try require(
        colour(part.colour) && part.roughness.isFinite && (0...1).contains(part.roughness)
          && part.metallic.isFinite && (0...1).contains(part.metallic), "material")
      try require(
        part.worldMatrix.count == 4
          && part.worldMatrix.allSatisfy { vector($0, count: 4) }
          && part.worldMatrix[0][3] == 0 && part.worldMatrix[1][3] == 0
          && part.worldMatrix[2][3] == 0 && part.worldMatrix[3][3] == 1,
        "affine world matrix")
      try require(!part.indirect || part.zone != .outside, "indirect receiver zone")
      try require(!part.physical || part.ownerScope == "environment", "immutable blockers only")
    }
    try require(
      lights.count == 6 && Set(lights.map(\.id)).count == 6,
      "six authored candle spots")
    for zone in Zone.allCases where zone != .outside {
      try require(lights.filter { $0.zone == zone }.count == 2, "two candles per floor")
    }
    for light in lights {
      try require(
        !light.id.isEmpty && light.type == "spot" && light.zone != .outside
          && vector(light.position) && vector(light.target) && light.position != light.target
          && colour(light.colour), "spot source")
      try require(
        light.intensity.isFinite && (1...40_000).contains(light.intensity)
          && light.radius.isFinite && (0.1...20).contains(light.radius)
          && light.blenderEnergyWatts.isFinite && light.blenderEnergyWatts > 0,
        "spot calibration")
      try require(
        light.innerAngleDegrees.isFinite && light.outerAngleDegrees.isFinite
          && light.innerAngleDegrees >= 0 && light.innerAngleDegrees < light.outerAngleDegrees
          && light.outerAngleDegrees <= 170 && light.shadow.enabled
          && light.shadow.lightSize.isFinite
          && (0...0.5).contains(light.shadow.lightSize), "spot cone/shadow")
    }
  }
}

/// A bounded native-light preview over the actual moving house scene, not a second game world.
@MainActor
final class HouseLighting {
  typealias Zone = HouseLightingDefinition.Zone
  let root = Entity()
  let definition: HouseLightingDefinition
  private let imageLight = Entity()
  #if DEBUG
    private var surfaces: [ModelEntity] = []
    private var surfaceZones: [Zone] = []
    private var indirectSurfaces: [(ModelEntity, PhysicallyBasedMaterial)] = []
    private var actorState: [[String: Any]] = []
    private var sunEnabled = true
    private var candleStateChanges = 0
  #endif
  private var candles: [SpotLight] = []
  private var suns: [DirectionalLight] = []
  private var blockers: HouseShadowBlockers!
  private var actors: [String: (models: [ModelEntity], zones: Set<Zone>)] = [:]
  private var memberships: [String: InteriorMembership] = [:]
  private var candlesEnabled = true
  private var shadowCandles: Set<Int> = []
  // A faint camera-facing fill keeps combat poses readable outside candle cones. It
  // reaches indoor actors only: no static receiver, outdoor actor or shadow pass.
  static let actorFillLayer = RenderLayer("lauder.house-lighting.actor-fill")
  private let actorFill = DirectionalLight()

  static func actorLayers(zones: Set<Zone>) -> Set<RenderLayer> {
    var layers = Set(zones.map(\.layer))
    if !zones.contains(.outside) { layers.insert(actorFillLayer) }
    return layers
  }

  init(owner: Entity, owners: [String: Entity], bundle: Bundle = .main) async throws {
    definition = try HouseLightingDefinition.load(bundle: bundle)
    let map = try await BakedIndirectTexture.load(
      definition.atlas, bundle: bundle,
      expectedFile: "house-indirect.rgba16f")
    root.name = "house-lighting"
    owner.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0))
    imageLight.name = "house-lighting.image-light.none"
    imageLight.components.set(ImageBasedLightComponent(source: .none))
    root.addChild(imageLight)
    var positions: [[Float]] = []
    var indices: [UInt32] = []
    for part in definition.parts where part.physical {
      let columns = part.worldMatrix.map { SIMD4($0[0], $0[1], $0[2], $0[3]) }
      let matrix = simd_float4x4(columns: (columns[0], columns[1], columns[2], columns[3]))
      let start = UInt32(positions.count)
      positions += part.positions.map {
        let world = matrix * SIMD4($0[0], $0[1], $0[2], 1)
        return [world.x, world.y, world.z]
      }
      indices += part.indices.map { $0 + start }
    }
    blockers = try HouseShadowBlockers(
      positions: positions, indices: indices, imageLight: imageLight)
    root.addChild(blockers.root)
    // Finish allocation before replacing an owner's checked primitive appearance.
    var replacements: [(Entity, ModelEntity)] = []
    for part in definition.parts {
      guard let parent = owners[part.ownerKey], parent is ModelEntity else {
        throw SpriteAtlas.Failure.invalid("house lighting owner: " + part.ownerKey)
      }
      var mesh = MeshDescriptor(name: part.id)
      mesh.positions = .init(part.positions.map { SIMD3($0[0], $0[1], $0[2]) })
      mesh.normals = .init(part.normals.map { SIMD3($0[0], $0[1], $0[2]) })
      mesh.textureCoordinates = .init(part.uvs.map { SIMD2($0[0], $0[1]) })
      mesh.primitives = .triangles(part.indices)
      var material = PhysicallyBasedMaterial()
      material.baseColor = .init(tint: Self.colour(part.colour))
      material.roughness = .init(floatLiteral: part.roughness)
      material.metallic = .init(floatLiteral: part.metallic)
      material.faceCulling = .back
      if part.indirect {
        material.emissiveColor = .init(texture: .init(map))
        material.emissiveIntensity = 1
      }
      let model = ModelEntity(
        mesh: try MeshResource.generate(from: [mesh]), materials: [material])
      model.name = part.id
      model.components.set(RenderLayerComponent(layer: part.zone.layer))
      model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
      model.components.set(DynamicLightShadowComponent(castsShadow: false))
      #if DEBUG
        surfaces.append(model)
        surfaceZones.append(part.zone)
        if part.indirect { indirectSurfaces.append((model, material)) }
      #endif
      replacements.append((parent, model))
    }
    for (parent, child) in replacements {
      (parent as? ModelEntity)?.model = nil
      parent.addChild(child)
    }
    // Includes caps, markers and authored Unlit parts; material semantics remain intact.
    for model in Self.models(in: owner)
    where model.components[ImageBasedLightReceiverComponent.self] == nil {
      model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
      model.components.set(RenderLayerComponent(layer: Zone.outside.layer))
      model.components.set(DynamicLightShadowComponent(castsShadow: false))
    }
    buildLights()
    owner.addChild(root)
  }

  private static func colour(_ value: [Float]) -> UIColor {
    UIColor(red: CGFloat(value[0]), green: CGFloat(value[1]), blue: CGFloat(value[2]), alpha: 1)
  }
  private static func models(in node: Entity) -> [ModelEntity] {
    var result: [ModelEntity] = []
    var pending = [node]
    while let entity = pending.popLast() {
      if let model = entity as? ModelEntity, model.model != nil { result.append(model) }
      pending.append(contentsOf: entity.children)
    }
    return result
  }

  func registerActor(_ id: String, root: Entity) {
    guard actors[id] == nil else { return }
    let models = Self.models(in: root)
    for model in models {
      model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: imageLight))
      model.components.set(DynamicLightShadowComponent(castsShadow: true))
    }
    actors[id] = (models, [])
  }

  static func zones(fighter: DuelFighter, inside: Bool) -> Set<Zone> {
    inside ? Set(fighter.location.connectedLevels.map(Zone.init)) : [.outside]
  }

  func present(hero: DuelFighter, heroInside: Bool, opponents: [DuelOpponent]) {
    let values: [(String, DuelFighter, Bool)] =
      [("hero", hero, heroInside)]
      + opponents.map {
        let id = "enemy.\($0.id)"
        var membership = memberships[id] ?? InteriorMembership()
        membership.update(position: $0.fighter.position, level: $0.fighter.location.level)
        memberships[id] = membership
        return (id, $0.fighter, membership.inside)
      }
    #if DEBUG
      actorState = []
    #endif
    var relevantZones: Set<Zone> = []
    for (id, fighter, inside) in values {
      guard var actor = actors[id] else { continue }
      let zones = Self.zones(fighter: fighter, inside: inside)
      relevantZones.formUnion(zones)
      if zones != actor.zones {
        for model in actor.models {
          model.components.set(RenderLayerComponent(layers: .init(Self.actorLayers(zones: zones))))
        }
        actor.zones = zones
        actors[id] = actor
      }
      #if DEBUG
        actorState.append([
          "id": id, "zones": zones.map(\.rawValue).sorted(),
          "position": [
            fighter.position.x, fighter.location.elevation(at: fighter.position),
            fighter.position.y,
          ],
          "models": actor.models.count,
          "boundNoIBL": actor.models.filter {
            $0.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === imageLight
          }.count,
          "layersValid": actor.models.allSatisfy {
            $0.components[RenderLayerComponent.self]?.layers
              == .init(Self.actorLayers(zones: zones))
          },
        ])
      #endif
    }
    // A visible actor keeps both lamps on its occupied floor (both endpoint floors on a ramp).
    // Every enabled candle keeps a physical shadow map; an unshadowed lamp would leak through
    // camera-cut partitions. Ordinary travel needs two spots; a stair crossing can need four.
    let relevant = Set(
      definition.lights.enumerated().compactMap { index, light in
        relevantZones.contains(light.zone) ? index : nil
      })
    if relevant != shadowCandles {
      shadowCandles = relevant
      updateShadows()
    }
  }

  private func buildLights() {
    actorFill.name = "house-lighting.actor-fill"
    actorFill.light.color = .white
    actorFill.light.intensity = 300
    actorFill.light.isRealWorldProxy = false
    actorFill.light.layers = [Self.actorFillLayer]
    actorFill.look(at: .zero, from: WorldCamera.offset, relativeTo: nil)
    actorFill.shadow = nil
    root.addChild(actorFill)
    for specification in definition.lights {
      let light = SpotLight()
      light.name = specification.id
      light.light.color = Self.colour(specification.colour)
      light.light.intensity = specification.intensity
      light.light.attenuationRadius = specification.radius
      light.light.innerAngleInDegrees = specification.innerAngleDegrees
      light.light.outerAngleInDegrees = specification.outerAngleDegrees
      light.light.layers = [specification.zone.layer]
      light.look(
        at: SIMD3(specification.target[0], specification.target[1], specification.target[2]),
        from: SIMD3(
          specification.position[0], specification.position[1], specification.position[2]),
        relativeTo: nil)
      root.addChild(light)
      candles.append(light)
    }
    let lighting = WorldDefinition.shared.lighting
    for (name, specification) in [("key", lighting.key), ("fill", lighting.fill)] {
      let light = DirectionalLight()
      light.name = "house-lighting.sun." + name
      light.light.color = Self.colour(specification.colour)
      light.light.intensity = specification.energy * 1_000
      light.light.layers = [Zone.outside.layer]
      light.light.isRealWorldProxy = false
      let centre = SIMD3<Float>(-7, 1, -2.5)
      let direction = SIMD3(
        specification.direction[0], specification.direction[1], specification.direction[2])
      light.look(at: centre, from: centre - direction * 40, relativeTo: nil)
      var shadow = DirectionalLightComponent.Shadow()
      shadow.shadowProjection = .fixed(zNear: 0.01, zFar: 85, orthographicScale: 46)
      shadow.cascades = .fixed(1)
      shadow.cullModeOverride = .some(.none)
      shadow.layers = [Zone.outside.layer, HouseShadowBlockers.layer]
      light.shadow = name == "key" ? shadow : nil
      root.addChild(light)
      suns.append(light)
    }
    updateShadows()
  }

  private func updateShadows() {
    for (index, light) in candles.enumerated() {
      let value = definition.lights[index]
      let enabled = candlesEnabled && shadowCandles.contains(index)
      guard light.isEnabled != enabled else { continue }
      light.isEnabled = enabled
      #if DEBUG
        candleStateChanges += 1
      #endif
      if enabled && value.shadow.enabled {
        var shadow = SpotLightComponent.Shadow()
        shadow.quality = .medium
        shadow.lightSize = value.shadow.lightSize
        shadow.cullModeOverride = .some(.none)
        shadow.layers = [value.zone.layer, HouseShadowBlockers.layer]
        light.shadow = shadow
      } else {
        light.shadow = nil
      }
    }
  }

  #if DEBUG
    func setControls(sun: Bool, candles: Bool, blockers enabled: Bool) {
      sunEnabled = sun
      candlesEnabled = candles
      for light in suns { light.isEnabled = sun }
      blockers.root.isEnabled = enabled
      for (model, original) in indirectSurfaces {
        var material = original
        material.emissiveIntensity = candles ? 1 : 0
        model.model?.materials = [material]
      }
      updateShadows()
    }

    var validationErrors: [String] {
      var errors: [String] = []
      if imageLight.components[ImageBasedLightComponent.self]
        != ImageBasedLightComponent(source: .none)
      {
        errors.append("image-based light source changed")
      }
      if root.parent?.components[EnvironmentLightingConfigurationComponent.self]?
        .environmentLightingWeight != 0
      {
        errors.append("environment probe weight changed")
      }
      for (model, zone) in zip(surfaces, surfaceZones) {
        if model.components[RenderLayerComponent.self]?.layers != [zone.layer] {
          errors.append("static receiver zone: " + model.name)
        }
      }
      if surfaces.contains(where: {
        $0.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight !== imageLight
      }) {
        errors.append("static receiver missing explicit no-IBL binding")
      }
      for (id, actor) in actors where !actor.zones.isEmpty {
        if actor.models.contains(where: {
          $0.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight !== imageLight
            || $0.components[RenderLayerComponent.self]?.layers
              != .init(Self.actorLayers(zones: actor.zones))
        }) {
          errors.append("actor receiver/layer binding: " + id)
        }
      }
      for (index, light) in candles.enumerated() {
        if light.light.layers != [definition.lights[index].zone.layer] {
          errors.append("candle receiver layers: " + light.name)
        }
        let shadow = light.components[SpotLightComponent.Shadow.self]
        if (shadow != nil) != (candlesEnabled && shadowCandles.contains(index)) {
          errors.append("candle shadow/direct-light mismatch")
        }
        if let shadow,
          shadow.layers != [definition.lights[index].zone.layer, HouseShadowBlockers.layer]
            || shadow.cullModeOverride != .some(.none)
        {
          errors.append("candle physical caster layers")
        }
      }
      for sun in suns {
        if sun.light.layers != [Zone.outside.layer] { errors.append("sun receiver layers") }
        let shadow = sun.components[DirectionalLightComponent.Shadow.self]
        if sun.name.hasSuffix(".key") {
          if shadow?.layers != [Zone.outside.layer, HouseShadowBlockers.layer]
            || shadow?.cullModeOverride != .some(.none)
          {
            errors.append("sun physical caster layers/culling")
          }
        } else if shadow != nil {
          errors.append("fill sun must not allocate a shadow")
        }
      }
      if actorFill.light.layers != [Self.actorFillLayer]
        || actorFill.components[DirectionalLightComponent.Shadow.self] != nil
      {
        errors.append("actor-only shadowless fill")
      }
      return errors
    }

    var snapshot: [String: Any] {
      [
        "enabled": root.isEnabledInHierarchy, "nativeExposure": definition.camera.nativeExposure,
        "validationErrors": validationErrors,
        "environmentWeight": root.parent?.components[
          EnvironmentLightingConfigurationComponent.self]?.environmentLightingWeight ?? -1,
        "imageBasedLight": "none",
        "sunEnabled": sunEnabled, "candlesEnabled": candlesEnabled,
        "worldSHA256": definition.worldSHA256,
        "indirect": [
          "sha256": definition.atlas.sha256, "bytes": definition.atlas.bytes,
          "receivers": indirectSurfaces.count, "enabled": candlesEnabled,
          "actorReceivesBakedGI": false,
        ],
        "surfaces": surfaces.count,
        "boundNoIBL": surfaces.filter {
          $0.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === imageLight
        }.count,
        "actors": actorState,
        "candleStateChanges": candleStateChanges,
        "actorFill": [
          "intensity": actorFill.light.intensity,
          "layers": actorFill.light.layers.map(\.description),
          "shadow": actorFill.components[DirectionalLightComponent.Shadow.self] != nil,
        ],
        "physicalBlockers": [
          "enabled": blockers.root.isEnabledInHierarchy,
          "independentRoot": blockers.root.parent === root,
          "cameraCutDoesNotAffectBlockers": blockers.root.parent === root
            && blockers.root.components[ClippingComponent.self] == nil,
          "visibilityMethod": "fixed-orthographic-camera-away-backfaces",
          "layer": HouseShadowBlockers.layer.description,
          "vertices": blockers.vertexCount, "indices": blockers.indexCount,
        ],
        "sun": suns.map {
          [
            "id": $0.name, "enabled": $0.isEnabledInHierarchy,
            "intensity": $0.light.intensity, "layers": $0.light.layers.map(\.description),
            "shadow": $0.components[DirectionalLightComponent.Shadow.self] != nil,
            "shadowLayers": $0.components[DirectionalLightComponent.Shadow.self]?.layers?.map(
              \.description
            ).sorted() ?? [],
            "shadowDoubleSided": $0.components[DirectionalLightComponent.Shadow.self]?
              .cullModeOverride == .some(.none),
            "fixedShadowProjection": $0.components[DirectionalLightComponent.Shadow.self]?
              .shadowProjection == .fixed(zNear: 0.01, zFar: 85, orthographicScale: 46),
          ] as [String: Any]
        },
        "candles": candles.enumerated().map { index, light in
          [
            "id": light.name, "zone": definition.lights[index].zone.rawValue,
            "enabled": light.isEnabledInHierarchy, "intensity": light.light.intensity,
            "layers": light.light.layers.map(\.description),
            "shadow": light.components[SpotLightComponent.Shadow.self] != nil,
            "shadowLayers": light.components[SpotLightComponent.Shadow.self]?.layers?.map(
              \.description
            ).sorted() ?? [],
            "shadowDoubleSided": light.components[SpotLightComponent.Shadow.self]?.cullModeOverride
              == .some(.none),
          ] as [String: Any]
        },
      ]
    }
  #endif
}
