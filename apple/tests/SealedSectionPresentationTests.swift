import RealityKit
import Testing
import UIKit
import simd

@testable import Lauder

@MainActor
struct SealedSectionPresentationTests {
  private let view = CameraProjection(
    eye: [10, 10, 10], target: .zero, fieldOfView: 24, aspect: 2, orthographicHeight: 20)
  private let definition = SectionCutaway.Section(
    minimum: .zero, maximum: [4, 9, 4], levels: [0.28, 3, 6])

  @Test func reducingASectionReusesItsPiecesAndSealsTheEntireFootprint() throws {
    let root = Entity()
    let section = SealedSectionPresentation(id: "house", definition: definition, in: root)
    let base = box(in: root, name: "base", minimum: .zero, maximum: [4, 0.28, 4])
    let upper = box(in: root, name: "upper", minimum: [0, 6, 0], maximum: [4, 9, 4])
    let interior = box(in: root, name: "interior", minimum: [1, 0, 1], maximum: [2, 1, 2])
    section.register(
      entity: base, role: .exterior, minimum: .zero, maximum: [4, 0.28, 4], storey: 0)
    section.register(
      entity: upper, role: .exterior, minimum: [0, 6, 0], maximum: [4, 9, 4], storey: 6)
    section.register(
      entity: interior, role: .interior, minimum: [1, 0, 1], maximum: [2, 1, 2], storey: 0)
    let originalMesh = try #require(upper.model?.mesh)
    let entities = descendants(root).map(ObjectIdentifier.init)
    for _ in 0..<20 {
      section.present(
        bodies: [.init(at: [-1, 0, -1])], projection: view, deltaTime: 1 / 60,
        interiorEligible: false)
      #expect(
        base.isEnabledInHierarchy && !upper.isEnabledInHierarchy && !interior.isEnabledInHierarchy)
      #expect(section.height == 0.28 && section.capVisible)
      let bounds = section.cap.visualBounds(relativeTo: root)
      #expect(simd_distance(SIMD2(bounds.min.x, bounds.min.z), [0, 0]) < 0.0001)
      #expect(simd_distance(SIMD2(bounds.max.x, bounds.max.z), [4, 4]) < 0.0001)
      #expect(abs(bounds.max.y - (0.28 - 0.006)) < 0.0001)
      #expect(descendants(root).map(ObjectIdentifier.init) == entities)
      #expect(upper.model?.mesh === originalMesh)
      for entity in descendants(root) {
        #expect(entity.components[CollisionComponent.self] == nil)
        #expect(entity.components[PhysicsBodyComponent.self] == nil)
        #expect(entity.components[OpacityComponent.self] == nil)
      }
    }
    let material = try #require(section.cap.model?.materials.first as? UnlitMaterial)
    #expect(material.color.tint.cgColor.alpha == 1)
    #expect(section.validationErrors.isEmpty)
    section.present(bodies: [], projection: view, deltaTime: 0, interiorEligible: true)
    #expect(!section.capVisible && section.height == nil && interior.isEnabledInHierarchy)
    #expect(base.isEnabledInHierarchy && upper.isEnabledInHierarchy)
  }

  @Test func crossingParentClipsRotatedAndBakedChildrenInItsOwnFrame() throws {
    let root = Entity()
    let section = SealedSectionPresentation(id: "crossing", definition: definition, in: root)
    let parent = Entity()
    parent.name = "stair-parent"
    parent.position = [1, 0, 2]
    root.addChild(parent)
    let child = box(in: parent, name: "baked-stair-face", minimum: [0, 0, 0], maximum: [1, 4, 1])
    child.orientation = simd_quatf(angle: 0.4, axis: [0, 0, 1])
    let original = child.transform
    section.register(
      entity: parent, role: .crossing, minimum: [1, 0, 2], maximum: [2, 4, 3], storey: 0)
    section.present(
      bodies: [.init(at: [-1, 0, -1])], projection: view, deltaTime: 0,
      interiorEligible: false)
    let clip = try #require(parent.components[ClippingComponent.self])
    #expect(clip.shouldClipChildren && clip.shouldClipSelf && clip.featheredEdge == .none)
    #expect(simd_distance(clip.bounds.min, [-1, 0, -2]) < 0.0001)
    #expect(simd_distance(clip.bounds.max, [3, 0.28, 2]) < 0.0001)
    #expect(child.parent === parent && child.transform == original)
    #expect(
      child.components[ClippingComponent.self] == nil,
      "The stable parent owns nested material faces")
    #expect(section.registeredEntities.count == 1 && section.registeredEntities[0] === parent)
    #expect(section.validationErrors.isEmpty)
    section.reset()
    #expect(!section.capVisible && parent.components[ClippingComponent.self] == nil)
    section.present(
      bodies: [], projection: view, deltaTime: 0, interiorEligible: false, forceFull: true)
    #expect(parent.isEnabledInHierarchy && parent.components[ClippingComponent.self] == nil)
  }

  @Test func openingShroudsHaveNoCollisionAndDisappearOnInteriorEligibility() throws {
    let root = Entity()
    let section = SealedSectionPresentation(id: "door", definition: definition, in: root)
    let opening = box(in: root, name: "door-shroud", minimum: [0, 0, 0], maximum: [0.1, 3, 2])
    section.register(
      entity: opening, role: .opening, minimum: [0, 0, 0], maximum: [0.1, 3, 2], storey: 0)
    section.present(
      bodies: [.init(at: [-1, 0, -1])], projection: view, deltaTime: 0, interiorEligible: false)
    #expect(opening.isEnabledInHierarchy && opening.components[ClippingComponent.self] != nil)
    #expect(opening.components[CollisionComponent.self] == nil)
    section.present(bodies: [], projection: view, deltaTime: 0, interiorEligible: true)
    #expect(!opening.isEnabledInHierarchy && opening.components[ClippingComponent.self] == nil)
  }

  @Test func anExposedDoorwayBodyRevealsOnlyItsOpeningAndUpdatesTheVisibilityCache() {
    let root = Entity()
    let section = SealedSectionPresentation(id: "exposed-door", definition: definition, in: root)
    let opening = box(in: root, name: "door-shroud", minimum: .zero, maximum: [0.1, 3, 2])
    let interior = box(in: root, name: "concealed-room", minimum: [1, 0, 1], maximum: [2, 1, 2])
    section.register(
      entity: opening, role: .opening, minimum: .zero, maximum: [0.1, 3, 2], storey: 0,
      exposesForThreats: true)
    section.register(
      entity: interior, role: .interior, minimum: [1, 0, 1], maximum: [2, 1, 2], storey: 0)
    let hero = SectionCutaway.Body(at: [-1, 0, -1])
    section.present(bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false)
    #expect(opening.isEnabledInHierarchy && !interior.isEnabledInHierarchy && section.capVisible)
    section.present(
      bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false,
      openingBodies: [.init(at: [0.05, 0, 1])])
    #expect(!opening.isEnabledInHierarchy && opening.components[ClippingComponent.self] == nil)
    #expect(!interior.isEnabledInHierarchy && section.capVisible && section.height == 0.28)
    // Moving the already-eligible body away must restore the shroud even though the cap
    // height and interior eligibility did not change; the render cache must include openings.
    section.present(
      bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false,
      openingBodies: [.init(at: [5, 0, 5])])
    #expect(opening.isEnabledInHierarchy && opening.components[ClippingComponent.self] != nil)
    #expect(!interior.isEnabledInHierarchy && section.capVisible)
    section.present(bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false)
    #expect(opening.isEnabledInHierarchy && !interior.isEnabledInHierarchy)
  }

  @Test func anOccupiedWindowStaysSealedOutsideAndOpensOnlyForInteriorEligibility() throws {
    let root = Entity()
    let section = SealedSectionPresentation(id: "window", definition: definition, in: root)
    let window = box(
      in: root, name: "window-shroud", minimum: [0, 1.1, 1], maximum: [0.1, 1.9, 2])
    let interior = box(in: root, name: "concealed-room", minimum: [1, 0, 1], maximum: [2, 1, 2])
    section.register(
      entity: window, role: .opening, minimum: [0, 1.1, 1], maximum: [0.1, 1.9, 2], storey: 0)
    section.register(
      entity: interior, role: .interior, minimum: [1, 0, 1], maximum: [2, 1, 2], storey: 0)
    let hero = SectionCutaway.Body(at: [-1, 0, -1])
    let threat = SectionCutaway.Body(at: [0.05, 0, 1.5])
    for full in [true, false] {
      section.present(
        bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false, forceFull: full,
        openingBodies: [threat])
      #expect(window.isEnabledInHierarchy && !interior.isEnabledInHierarchy)
      #expect(section.capVisible == !full)
      #expect((window.components[ClippingComponent.self] == nil) == full)
      #expect(window.components[CollisionComponent.self] == nil)
      #expect(window.components[OpacityComponent.self] == nil)
    }
    section.present(
      bodies: [], projection: view, deltaTime: 0, interiorEligible: true, openingBodies: [threat])
    #expect(!window.isEnabledInHierarchy && interior.isEnabledInHierarchy && !section.capVisible)
    #expect(window.components[ClippingComponent.self] == nil)
    section.present(
      bodies: [hero], projection: view, deltaTime: 0, interiorEligible: false, forceFull: true,
      openingBodies: [threat])
    #expect(window.isEnabledInHierarchy && !interior.isEnabledInHierarchy)
    #expect(section.validationErrors.isEmpty)
  }

  @Test func aFloatingLintelNeedsNoFakeBaseToFollowTheSealedSection() {
    let root = Entity()
    let section = SealedSectionPresentation(id: "lintel", definition: definition, in: root)
    let lintel = box(in: root, name: "header", minimum: [0, 2.2, 0], maximum: [4, 2.8, 0.3])
    section.register(
      entity: lintel, role: .exterior, minimum: [0, 2.2, 0], maximum: [4, 2.8, 0.3], storey: 0)
    section.present(
      bodies: [], projection: view, deltaTime: 0, interiorEligible: false, forceFull: true)
    #expect(lintel.isEnabledInHierarchy && section.validationErrors.isEmpty)
    section.present(
      bodies: [.init(at: [-1, 0, -1])], projection: view, deltaTime: 0, interiorEligible: false)
    #expect(!lintel.isEnabledInHierarchy && section.capVisible && section.height == 0.28)
    #expect(section.registeredEntities.count == 1)
    section.present(bodies: [], projection: view, deltaTime: 0, interiorEligible: true)
    #expect(lintel.isEnabledInHierarchy && !section.capVisible)
  }

  @Test func ownershipAndUnsplitCrossingErrorsIdentifyTheOffendingPiece() {
    let root = Entity()
    let section = SealedSectionPresentation(id: "invalid", definition: definition, in: root)
    let rising = box(in: root, name: "unclipped-ramp", minimum: .zero, maximum: [1, 4, 1])
    section.register(
      entity: rising, role: .exterior, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    section.register(
      entity: rising, role: .crossing, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    #expect(section.registeredEntities.count == 1)
    #expect(
      section.validationErrors.contains { $0.contains("Duplicate") && $0.contains(rising.name) })
    #expect(
      section.validationErrors.contains {
        $0.contains("Unsplit crossing") && $0.contains(rising.name)
      })
    let rotated = Entity()
    rotated.name = "rotated-owner"
    rotated.orientation = simd_quatf(angle: 0.2, axis: [0, 1, 0])
    root.addChild(rotated)
    section.register(
      entity: rotated, role: .crossing, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    #expect(
      section.validationErrors.contains {
        $0.contains("world aligned") && $0.contains(rotated.name)
      })
  }

  @Test func independentSectionCapsDoNotRoofOverThePassageBetweenThem() {
    let root = Entity()
    let left = SealedSectionPresentation(id: "left", definition: definition, in: root)
    let right = SealedSectionPresentation(
      id: "right",
      definition: .init(minimum: [6, 0, 0], maximum: [10, 9, 4], levels: [0.28, 3, 6]), in: root)
    left.present(
      bodies: [.init(at: [-1, 0, -1])], projection: view, deltaTime: 0, interiorEligible: false)
    right.present(
      bodies: [.init(at: [5, 0, -1])], projection: view, deltaTime: 0, interiorEligible: false)
    #expect(left.capVisible && right.capVisible)
    let a = left.cap.visualBounds(relativeTo: root)
    let b = right.cap.visualBounds(relativeTo: root)
    #expect(a.max.x == 4 && b.min.x == 6)
    #expect(a.max.x < 5 && b.min.x > 5, "The actual two-metre outdoor passage remains open")
    left.present(bodies: [], projection: view, deltaTime: 0, interiorEligible: true)
    #expect(!left.capVisible && right.capVisible, "One section's membership cannot uncover another")
  }

  @Test func unregisteredRisingGeometryNeedsARegisteredStableParent() {
    let root = Entity()
    let section = SealedSectionPresentation(id: "coverage", definition: definition, in: root)
    let parent = Entity()
    parent.name = "ramp-parent"
    root.addChild(parent)
    let ramp = box(in: parent, name: "ramp-surface", minimum: .zero, maximum: [1, 4, 1])
    let missing = SealedSectionPresentation.ownershipErrors(expected: [ramp], sections: [section])
    #expect(!missing.isEmpty && missing.contains { $0.contains(ramp.name) })
    section.register(
      entity: parent, role: .crossing, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    #expect(
      SealedSectionPresentation.ownershipErrors(expected: [ramp], sections: [section]).isEmpty)
  }

  @Test func aChildAndItsAncestorCannotAssignTheSameGeometryToDifferentSections() {
    let root = Entity()
    let first = SealedSectionPresentation(id: "first", definition: definition, in: root)
    let second = SealedSectionPresentation(id: "second", definition: definition, in: root)
    let parent = Entity()
    parent.name = "shared-parent"
    root.addChild(parent)
    let child = box(in: parent, name: "shared-surface", minimum: .zero, maximum: [1, 4, 1])
    first.register(entity: parent, role: .crossing, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    second.register(entity: child, role: .interior, minimum: .zero, maximum: [1, 4, 1], storey: 0)
    let errors = SealedSectionPresentation.ownershipErrors(
      expected: [child], sections: [first, second])
    #expect(!errors.isEmpty && errors.contains { $0.contains(child.name) })
  }

  @Test func aCapThatLeavesPartOfItsFootprintOpenFailsValidation() {
    let root = Entity()
    let section = SealedSectionPresentation(id: "cap-coverage", definition: definition, in: root)
    #expect(section.validationErrors.isEmpty)
    section.cap.scale.x = 0.5
    #expect(!section.validationErrors.isEmpty)
    section.cap.scale.x = 1
    #expect(section.validationErrors.isEmpty)
  }

  @Test func roofedWalkableCellsHaveInteriorMembershipAndDoorsLinkTwoKnownSpaces() throws {
    for level in DungeonLayout.levels {
      let first = try #require(level.floors.first)
      // Sample the actual roofed floor geometry, independently of the volumes being checked.
      // Deriving this loop from those volumes would miss a gap or a mistakenly shortened volume.
      let bounds =
        level.id == .ground
        ? DungeonLayout.buildingBounds
        : PartyMotion.Box(
          minimum: level.floors.reduce(first.minimum) { simd_min($0, $1.minimum) },
          maximum: level.floors.reduce(first.maximum) { simd_max($0, $1.maximum) })
      let solids = DungeonLayout.obstacles(shortcutOpen: false, level: level.id)
      for x in stride(from: bounds.minimum.x + 0.25, through: bounds.maximum.x - 0.25, by: 0.5) {
        for z in stride(from: bounds.minimum.y + 0.25, through: bounds.maximum.y - 0.25, by: 0.5) {
          let point = SIMD2<Float>(x, z)
          guard level.floors.contains(where: { $0.contains(point) }),
            !solids.contains(where: { $0.contains(point) })
          else { continue }
          #expect(DungeonLayout.interiorContains(point, level: level.id))
          #expect(
            DungeonLayout.interiorVolumes.filter {
              $0.level == level.id && $0.bounds.contains(point)
            }.count == 1,
            "Every roofed walkable cell needs one interior owner")
        }
      }
    }
    let knownSpaces: Set<String> = ["outdoors", "workshop", "hall", "service"]
    for door in DungeonLayout.doorways {
      #expect(door.spaces.count == 2 && Set(door.spaces).count == 2)
      #expect(Set(door.spaces).isSubset(of: knownSpaces))
    }
    #expect(DungeonLayout.stairs.isEmpty)
    let upperExterior = DungeonLayout.buildingBounds.minimum - SIMD2<Float>(repeating: 1)
    #expect(
      !DungeonLayout.interiorContains(upperExterior, level: .upper),
      "Upper elevation alone is not indoors")
    #expect(!DungeonLayout.interiorContains(DungeonLayout.heroSpawn, level: .ground))
  }

  private func box(in root: Entity, name: String, minimum: SIMD3<Float>, maximum: SIMD3<Float>)
    -> ModelEntity
  {
    let entity = ModelEntity(
      mesh: .generateBox(size: maximum - minimum), materials: [SimpleMaterial()])
    entity.name = name
    entity.position = (minimum + maximum) / 2
    root.addChild(entity)
    return entity
  }

  private func descendants(_ entity: Entity) -> [Entity] {
    [entity] + entity.children.flatMap(descendants)
  }
}
