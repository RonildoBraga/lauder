import RealityKit
import UIKit
import simd

/// A presentation-only atlas silhouette. Architecture remains opaque while the normal hero
/// overpaints its visible pixels after this cue, leaving the tint on the hidden pixels.
@MainActor
final class HeroOcclusionCue {
  let entity: ModelEntity
  private(set) var frameID: String?
  var visible: Bool { entity.isEnabledInHierarchy }

  private struct Binding: Equatable {
    let frame: String
    let page: Int
    let offset: SIMD2<Float>
    let scale: SIMD2<Float>
    let rotation: Float
  }

  private let materials: [UnlitMaterial]
  private let right: SIMD3<Float>
  private let up: SIMD3<Float>
  private let orientation: simd_quatf
  private let pixelsPerMetre: Float
  private let group = ModelSortGroup(depthPass: nil)
  private var binding: Binding?
  private var sortedGeneration: Int?
  private var sorted: [(entity: Entity, previous: ModelSortGroupComponent?)] = []

  init(resources: SpritePilot.Resources) throws {
    let yaw = resources.atlas.camera.yawDegrees * .pi / 180
    let pitch = resources.atlas.camera.pitchDegrees * .pi / 180
    right = [cos(yaw), 0, -sin(yaw)]
    up = [-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch)]
    orientation = simd_quatf(simd_float3x3(columns: (right, up, simd_cross(right, up))))
    pixelsPerMetre = resources.atlas.pixelsPerMetre
    materials = resources.textures.map { texture in
      var material = UnlitMaterial(applyPostProcessToneMap: false)
      var sampled = UnlitMaterial.Texture(texture)
      sampled.swizzle = .init(red: .one, green: .one, blue: .one, alpha: .alpha)
      material.color = .init(
        tint: UIColor(red: 0.35, green: 0.9, blue: 1, alpha: 1), texture: sampled)
      material.blending = .opaque
      material.opacityThreshold = 0.5
      material.readsDepth = false
      material.writesDepth = false
      material.faceCulling = .back
      return material
    }

    var descriptor = MeshDescriptor(name: "hero.exterior-silhouette.quad")
    descriptor.positions = .init([
      [-0.5, -0.5, 0], [0.5, -0.5, 0], [-0.5, 0.5, 0], [0.5, 0.5, 0],
    ])
    descriptor.normals = .init(Array(repeating: [0, 0, 1], count: 4))
    descriptor.textureCoordinates = .init([[0, 0], [1, 0], [0, 1], [1, 1]])
    descriptor.primitives = .triangles([0, 1, 2, 2, 1, 3])
    let mesh = try MeshResource.generate(from: [descriptor])
    entity = ModelEntity(mesh: mesh, materials: [materials[0]])
    entity.name = "hero.exterior-silhouette"
    entity.isEnabled = false
    entity.components.set(DynamicLightShadowComponent(castsShadow: false))
    entity.components.set(GroundingShadowComponent(castsShadow: false, receivesShadow: false))
  }

  func present(
    _ pilot: SpritePilot, hero: SIMD3<Float>, occluded: Bool, in scene: Entity, generation: Int = 0
  ) {
    guard occluded, pilot.isEnabled, let frame = pilot.boundFrame,
      let primary = pilot.card.model?.materials.first as? UnlitMaterial,
      hero.indices.allSatisfy({ hero[$0].isFinite })
    else {
      reset()
      return
    }
    if entity.parent !== scene {
      restoreSorting()
      scene.addChild(entity)
    }
    let uv = primary.textureCoordinateTransform
    let next = Binding(
      frame: frame.id, page: frame.page, offset: uv.offset, scale: uv.scale, rotation: uv.rotation)
    if binding != next {
      var material = materials[frame.page]
      material.textureCoordinateTransform = uv
      entity.model?.materials = [material]
      let width = Float(frame.rect[2])
      let height = Float(frame.rect[3])
      entity.scale = [width / pixelsPerMetre, height / pixelsPerMetre, 1]
      entity.orientation = orientation
      binding = next
      frameID = frame.id
    }
    entity.position =
      hero + right * ((Float(frame.rect[2]) / 2 - frame.pivot[0]) / pixelsPerMetre)
      + up * ((frame.pivot[1] - Float(frame.rect[3]) / 2) / pixelsPerMetre)
    if sortedGeneration != generation {
      restoreSorting()
      applySorting(in: scene)
      sortedGeneration = generation
    }
    entity.isEnabled = true
  }

  func reset() {
    entity.isEnabled = false
    frameID = nil
    binding = nil
    restoreSorting()
  }

  private func applySorting(in scene: Entity) {
    func visit(_ node: Entity) {
      if node.components[ModelComponent.self] != nil {
        sorted.append((node, node.components[ModelSortGroupComponent.self]))
        let order: Int32
        if node === entity {
          order = 1
        } else if node.name == "hero.sprite-pilot.card"
          || node.name == "hero.sprite-pilot.silhouette"
        {
          order = 2
        } else {
          order = 0
        }
        node.components.set(ModelSortGroupComponent(group: group, order: order))
      }
      for child in node.children { visit(child) }
    }
    visit(scene)
  }

  private func restoreSorting() {
    for item in sorted where item.entity.components[ModelSortGroupComponent.self]?.group == group {
      if let previous = item.previous {
        item.entity.components.set(previous)
      } else {
        item.entity.components.remove(ModelSortGroupComponent.self)
      }
    }
    sorted.removeAll(keepingCapacity: true)
    sortedGeneration = nil
  }
}
