#if DEBUG
  import RealityKit
  import UIKit
  import simd

  /// Static greybox evidence for the same section policy as the house. It never joins gameplay.
  @MainActor
  final class CutawayFixture {
    enum Kind: String { case tall, passage }
    enum Control: String { case automatic, closed, base }

    let root: Entity
    let kind: Kind
    let control: Control
    private let sections: [SectionVisual]

    @MainActor
    private final class SectionVisual {
      let id: String
      let definition: SectionCutaway.Section
      let presentation: SealedSectionPresentation
      let interior: ModelEntity
      let roof: ModelEntity
      var height: Float? { presentation.height }

      init(
        id: String, footprint: PartyMotion.Box, height: Float, parent: Entity,
        uniformCap: Bool, control: Control
      ) {
        self.id = id
        let low = SIMD3<Float>(footprint.minimum.x, 0, footprint.minimum.y)
        let high = SIMD3<Float>(footprint.maximum.x, height, footprint.maximum.y)
        let definition = SectionCutaway.Section(
          minimum: low, maximum: high, levels: control == .base ? [0.28] : [0.28, 3, 6])
        self.definition = definition
        let width = high.x - low.x
        let depth = high.z - low.z
        let centre = (low + high) / 2
        let wall = UIColor(red: 0.58, green: 0.55, blue: 0.46, alpha: 1)
        let base = UIColor(red: 0.34, green: 0.32, blue: 0.28, alpha: 1)
        let roofColour = UIColor(red: 0.34, green: 0.30, blue: 0.25, alpha: 1)
        let owner = Entity()
        owner.name = "cutaway.fixture.\(id)"
        parent.addChild(owner)
        let presentation = SealedSectionPresentation(
          id: id, definition: definition, in: parent, capColour: uniformCap ? wall : roofColour)
        self.presentation = presentation
        let bands: [(Float, Float)] = [(0, 0.28), (0.28, 3), (3, 6), (6, height)]
        for (index, band) in bands.enumerated() {
          let (bottom, top) = band
          let y = (bottom + top) / 2
          let thickness: Float = 0.25
          let walls: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([thickness, top - bottom, depth], [low.x + thickness / 2, y, centre.z]),
            ([thickness, top - bottom, depth], [high.x - thickness / 2, y, centre.z]),
            (
              [width - thickness * 2, top - bottom, thickness],
              [centre.x, y, low.z + thickness / 2]
            ),
            (
              [width - thickness * 2, top - bottom, thickness],
              [centre.x, y, high.z - thickness / 2]
            ),
          ]
          for (side, value) in walls.enumerated() {
            let model = CutawayFixture.box(
              size: value.0, at: value.1, colour: index == 0 ? base : wall)
            model.name = "\(owner.name).wall.\(index).\(side)"
            owner.addChild(model)
            presentation.register(
              entity: model, role: .exterior, minimum: value.1 - value.0 / 2,
              maximum: value.1 + value.0 / 2, storey: bottom)
          }
        }
        // Leave a shallow wall lip so its top faces never compete with the roof plane.
        // The walls still reach `height`, preserving the full section's policy bounds.
        let roofSize = SIMD3<Float>(width, 0.08, depth)
        let roofPosition = SIMD3<Float>(centre.x, height - roofSize.y / 2 - 0.006, centre.z)
        let fullRoof = CutawayFixture.box(
          size: roofSize, at: roofPosition, colour: roofColour)
        fullRoof.name = "\(owner.name).roof"
        roof = fullRoof
        owner.addChild(fullRoof)
        presentation.register(
          entity: fullRoof, role: .exterior,
          minimum: roofPosition - roofSize / 2, maximum: roofPosition + roofSize / 2,
          storey: height)
        // A conspicuous negative-control payload. Exterior reduction never grants eligibility.
        interior = CutawayFixture.box(
          size: [width * 0.6, 1.5, depth * 0.6], at: [centre.x, 0.75, centre.z],
          colour: .magenta)
        interior.name = "\(owner.name).interior-ineligible"
        interior.isEnabled = false
        owner.addChild(interior)
        presentation.register(
          entity: interior, role: .interior,
          minimum: [centre.x - width * 0.3, 0, centre.z - depth * 0.3],
          maximum: [centre.x + width * 0.3, 1.5, centre.z + depth * 0.3], storey: 0)
      }

      func present(
        body: SectionCutaway.Body, projection: CameraProjection, deltaTime: Float,
        control: Control
      ) {
        presentation.present(
          bodies: [body], projection: projection, deltaTime: deltaTime,
          interiorEligible: false, forceFull: control == .closed)
      }
    }

    init(kind: Kind, control: Control = .automatic, uniformCap: Bool = false) {
      let root = Entity()
      self.root = root
      self.kind = kind
      self.control = control
      root.name = "cutaway.fixture.\(kind.rawValue)"
      let footprints: [(String, PartyMotion.Box)]
      switch kind {
      case .tall:
        footprints = [("tower", .init(minimum: [-2, -2], maximum: [2, 2]))]
      case .passage:
        footprints = [
          ("west", .init(minimum: [-5, -3], maximum: [-1.1, 3])),
          ("east", .init(minimum: [1.1, -3], maximum: [5, 3])),
        ]
      }
      sections = footprints.map {
        SectionVisual(
          id: $0.0, footprint: $0.1, height: 9, parent: root, uniformCap: uniformCap,
          control: control)
      }
      let floor = Self.box(
        size: [32, 0.18, 32], at: [0, -0.09, 0],
        colour: UIColor(red: 0.26, green: 0.31, blue: 0.28, alpha: 1))
      floor.name = "cutaway.fixture.outdoor-ground"
      root.addChild(floor)
      // A lower obstacle and distinct ground strip make available outdoor space visible.
      let route = Self.box(
        size: [kind == .passage ? 2.2 : 2, 0.006, 18], at: [0, 0.004, 0],
        colour: UIColor(red: 0.43, green: 0.39, blue: 0.31, alpha: 1))
      route.name = "cutaway.fixture.outdoor-route"
      root.addChild(route)
      let obstacle = Self.box(
        size: [0.7, 0.45, 0.7], at: [kind == .passage ? 0.6 : -3.2, 0.225, -0.6],
        colour: UIColor(red: 0.35, green: 0.38, blue: 0.39, alpha: 1))
      obstacle.name = "cutaway.fixture.outdoor-obstacle"
      root.addChild(obstacle)
    }

    func present(hero: SIMD3<Float>, projection: CameraProjection, deltaTime: Float) {
      let body = SectionCutaway.Body(at: hero)
      for section in sections {
        section.present(body: body, projection: projection, deltaTime: deltaTime, control: control)
      }
    }

    var levels: [String: Float] {
      Dictionary(
        uniqueKeysWithValues: sections.map { ($0.id, $0.height ?? $0.definition.maximum.y) })
    }
    var interiorVisible: Bool { sections.contains { $0.interior.isEnabledInHierarchy } }
    var capCount: Int { sections.filter { $0.presentation.capVisible }.count }
    var fullRoofCount: Int { sections.filter { $0.roof.isEnabledInHierarchy }.count }
    var validationErrors: [String] { sections.flatMap { $0.presentation.validationErrors } }

    var capBounds: [(minimum: SIMD3<Float>, maximum: SIMD3<Float>)] {
      sections.filter { $0.presentation.capVisible }.map {
        let bounds = $0.presentation.cap.visualBounds(relativeTo: root)
        return (bounds.min, bounds.max)
      }
    }

    private static func box(size: SIMD3<Float>, at position: SIMD3<Float>, colour: UIColor)
      -> ModelEntity
    {
      let entity = ModelEntity(
        mesh: .generateBox(size: size),
        materials: [SimpleMaterial(color: colour, isMetallic: false)])
      entity.position = position
      return entity
    }
  }
#endif
