import RealityKit
import UIKit
import simd

/// One section owns visibility on stable parents, including any baked material children.
/// Its cap is visual only; collision and interior/combat eligibility have separate owners.
@MainActor
final class SealedSectionPresentation {
  enum Role: String { case exterior, interior, crossing, opening }
  struct Piece {
    let entity: Entity
    let role: Role
    let minimum: SIMD3<Float>
    let maximum: SIMD3<Float>
    let storey: Float
  }

  let id: String
  let definition: SectionCutaway.Section
  let cap: ModelEntity
  let capSize: SIMD3<Float>
  let capRGB: SIMD3<Float>
  private let root: Entity
  private var pieces: [Piece] = []
  private var openings: [Int] = []
  private var state = SectionCutaway()
  private var duplicateNames: [String] = []
  private struct PresentationKey: Equatable {
    let height: Float?
    let inside: Bool
    let exposedOpenings: [Int]
  }
  private var key: PresentationKey?
  var height: Float? { state.height }
  var capVisible: Bool { cap.isEnabledInHierarchy }
  var registeredEntities: [Entity] { pieces.map(\.entity) }

  init(
    id: String, definition: SectionCutaway.Section, in root: Entity,
    capColour: UIColor = UIColor(red: 0.2, green: 0.28, blue: 0.29, alpha: 1)
  ) {
    self.id = id
    self.definition = definition
    self.root = root
    let size = definition.maximum - definition.minimum
    capSize = [size.x, 0.04, size.z]
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    capColour.getRed(&r, green: &g, blue: &b, alpha: &a)
    capRGB = [Float(r), Float(g), Float(b)]
    cap = ModelEntity(
      mesh: .generateBox(size: capSize),
      materials: [UnlitMaterial(color: capColour, applyPostProcessToneMap: false)])
    cap.name = "environment.section.\(id).cap"
    cap.position = [
      (definition.minimum.x + definition.maximum.x) / 2, definition.minimum.y,
      (definition.minimum.z + definition.maximum.z) / 2,
    ]
    cap.isEnabled = false
    root.addChild(cap)
  }

  func register(
    entity: Entity, role: Role, minimum: SIMD3<Float>, maximum: SIMD3<Float>, storey: Float,
    exposesForThreats: Bool = false
  ) {
    guard !pieces.contains(where: { $0.entity === entity }) else {
      duplicateNames.append(entity.name)
      return
    }
    if role == .opening && exposesForThreats { openings.append(pieces.count) }
    pieces.append(
      .init(entity: entity, role: role, minimum: minimum, maximum: maximum, storey: storey))
    key = nil
  }

  func present(
    bodies: [SectionCutaway.Body], projection: CameraProjection, deltaTime: Float,
    interiorEligible: Bool, forceFull: Bool = false, openingBodies: [SectionCutaway.Body] = []
  ) {
    if interiorEligible || forceFull {
      state.reset()
    } else {
      state.update(
        section: definition, bodies: bodies, projection: projection, deltaTime: deltaTime)
    }
    let level = state.height
    let exposed = openings.filter { index in
      let piece = pieces[index]
      return piece.role == .opening
        && openingBodies.contains { body in
          (0..<3).allSatisfy {
            body.minimum[$0] <= piece.maximum[$0] && body.maximum[$0] >= piece.minimum[$0]
          }
        }
    }
    let next = PresentationKey(height: level, inside: interiorEligible, exposedOpenings: exposed)
    guard next != key else { return }
    key = next
    cap.isEnabled = !interiorEligible && level != nil
    if let level { cap.position.y = level - 0.026 }
    for (index, piece) in pieces.enumerated() {
      if !interiorEligible { piece.entity.components.remove(OpacityComponent.self) }
      piece.entity.components.remove(ClippingComponent.self)
      switch piece.role {
      case .interior:
        piece.entity.isEnabled = interiorEligible
      case .exterior:
        piece.entity.isEnabled = level.map { piece.maximum.y <= $0 + 0.001 } ?? true
      case .crossing, .opening:
        piece.entity.isEnabled =
          piece.role != .opening || (!interiorEligible && !exposed.contains(index))
        if let level, piece.entity.isEnabled {
          // Crossing parents have the section's world-aligned frame. Their children may rotate.
          let low = piece.entity.convert(position: definition.minimum, from: root)
          let high = piece.entity.convert(
            position: [definition.maximum.x, level, definition.maximum.z], from: root)
          var clip = ClippingComponent(bounds: .init(min: low, max: high))
          clip.shouldClipChildren = true
          clip.shouldClipSelf = true
          clip.featheredEdge = .none
          piece.entity.components.set(clip)
        }
      }
    }
  }

  func reset() {
    state.reset()
    key = nil
    cap.isEnabled = false
    for piece in pieces { piece.entity.components.remove(ClippingComponent.self) }
  }

  /// Authoring errors are surfaced in normal checks, rather than patched by world coordinates.
  var validationErrors: [String] {
    var errors = duplicateNames.map { "Duplicate section ownership: \($0)" }
    let bounds = cap.visualBounds(relativeTo: root)
    if bounds.min.x > definition.minimum.x + 0.0001 || bounds.min.z > definition.minimum.z + 0.0001
      || bounds.max.x < definition.maximum.x - 0.0001
      || bounds.max.z < definition.maximum.z - 0.0001
    {
      errors.append("Cap does not seal its section footprint: \(id)")
    }
    for piece in pieces {
      if !piece.minimum.indices.allSatisfy({
        piece.minimum[$0].isFinite && piece.maximum[$0].isFinite
          && piece.minimum[$0] <= piece.maximum[$0]
      }) {
        errors.append("Invalid piece bounds: \(piece.entity.name)")
      }
      if piece.role == .exterior,
        definition.levels.contains(where: {
          $0 > piece.minimum.y + 0.001 && $0 < piece.maximum.y - 0.001
        })
      {
        errors.append("Unsplit crossing piece: \(piece.entity.name)")
      }
      if piece.role == .crossing || piece.role == .opening {
        let transform = piece.entity.transformMatrix(relativeTo: root)
        if simd_distance(
          SIMD3(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z), [1, 0, 0])
          > 0.0001
          || simd_distance(
            SIMD3(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z), [0, 1, 0])
            > 0.0001
          || simd_distance(
            SIMD3(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z), [0, 0, 1])
            > 0.0001
        {
          errors.append("Crossing parent must be world aligned: \(piece.entity.name)")
        }
      }
    }
    return errors
  }

  static func ownershipErrors(expected: [Entity], sections: [SealedSectionPresentation]) -> [String]
  {
    let registered = sections.flatMap(\.registeredEntities)
    return expected.compactMap { entity in
      var node: Entity? = entity
      var owners = 0
      while let current = node {
        owners += registered.filter { $0 === current }.count
        node = current.parent
      }
      return owners == 1 ? nil : "Expected one section owner (found \(owners)): \(entity.name)"
    }
  }
}
