import Foundation
import RealityKit
import UIKit
import simd

/// Authored scene data; runtime visibility and collision rules remain separate consumers.
struct WorldPresentationDefinition: Decodable, Sendable {
  struct Box: Decodable, Sendable {
    let size: [Float]
    let colour: [Float]
    let unlit: Bool
    let roughness: Float
    let metallic: Float
  }
  struct Node: Decodable, Sendable {
    let id: String
    let name: String
    let parent: String?
    let order: Int
    let position: [Float]
    let rotation: [Float]
    let enabled: Bool
    let box: Box?
    let spriteID: String?
  }
  struct Bounds: Decodable, Sendable {
    let minimum: [Float]
    let maximum: [Float]
    var body: SectionCutaway.Body {
      .init(minimum: Self.vector(minimum), maximum: Self.vector(maximum))
    }
    static func vector(_ a: [Float]) -> SIMD3<Float> { .init(a[0], a[1], a[2]) }
  }
  struct Section: Decodable, Sendable {
    let minimum: [Float]
    let maximum: [Float]
    let levels: [Float]
    let occluders: [Bounds]
    var runtime: SectionCutaway.Section {
      .init(
        minimum: Bounds.vector(minimum), maximum: Bounds.vector(maximum), levels: levels,
        occluders: occluders.map(\.body))
    }
  }
  struct Group: Decodable, Sendable {
    let level: Int
    let node: String
  }
  struct StairGroup: Decodable, Sendable {
    let id: Int
    let node: String
  }
  struct Context: Decodable, Sendable {
    let node: String
    let minimum: [Float]
    let maximum: [Float]
  }
  struct WallTop: Decodable, Sendable {
    let node: String
    let minimum: [Float]
    let maximum: [Float]
    let building: Bool
    let exterior: Bool
    let cut: Section
  }
  struct Piece: Decodable, Sendable {
    let node: String
    let role: String
    let minimum: [Float]
    let maximum: [Float]
    let storey: Float
  }
  struct Sealed: Decodable, Sendable {
    let id: String
    let definition: Section
    let capColour: [Float]
    let pieces: [Piece]
  }
  struct Opening: Decodable, Sendable {
    let shroud: String
    let floor: String
  }
  struct Environment: Decodable, Sendable {
    let nodes: [Node]
    let roof: String
    let cellarContext: String
    let floors: [Group]
    let walls: [Group]
    let stairs: [StairGroup]
    let site: [String]
    let contexts: [Context]
    let wallTops: [WallTop]
    let section: Sealed
    let openings: [Opening]
  }
  struct Cleared: Decodable, Sendable {
    let encounter: Int
    let node: String
  }
  struct Stage: Decodable, Sendable {
    let nodes: [Node]
    let bindings: [String: String]
    let doorways: [String]
    let cleared: [Cleared]
    let spriteRoots: [String]
  }
  let environment: Environment
  let stage: Stage

  enum Failure: Error, CustomStringConvertible {
    case invalid(String)
    var description: String {
      switch self {
      case .invalid(let reason): return "World presentation: " + reason
      }
    }
  }
  private struct Document: Decodable {
    let version: Int
    let id: String
    let presentation: WorldPresentationDefinition
  }
  static let shared: WorldPresentationDefinition = {
    do {
      guard let url = Bundle.main.url(forResource: "house-level", withExtension: "json") else {
        throw Failure.invalid("missing house-level.json")
      }
      return try load(data: Data(contentsOf: url))
    } catch { preconditionFailure("Invalid packaged world: \(error)") }
  }()

  static func load(data: Data) throws -> Self {
    let document = try JSONDecoder().decode(Document.self, from: data)
    guard document.version == 2 && document.id == "house" else {
      throw Failure.invalid("unsupported document")
    }
    try document.presentation.validate(layout: WorldDefinition.load(data: data).layout)
    return document.presentation
  }

  func validate(layout: WorldDefinition.Layout) throws {
    func require(_ ok: Bool, _ reason: String) throws { if !ok { throw Failure.invalid(reason) } }
    func vector(_ a: [Float], _ count: Int) -> Bool { a.count == count && a.allSatisfy(\.isFinite) }
    func bounds(_ low: [Float], _ high: [Float]) -> Bool {
      vector(low, 3) && vector(high, 3) && zip(low, high).allSatisfy { $0 < $1 }
    }
    func section(_ s: Section) throws {
      try require(
        bounds(s.minimum, s.maximum) && !s.levels.isEmpty
          && s.levels.allSatisfy { $0.isFinite && $0 > s.minimum[1] && $0 < s.maximum[1] },
        "section geometry")
      try require(
        s.levels == Array(Set(s.levels)).sorted() && !s.occluders.isEmpty
          && s.occluders.allSatisfy { bounds($0.minimum, $0.maximum) }, "section levels/occluders")
    }
    var captureIDs: Set<String> = []
    for nodes in [environment.nodes, stage.nodes] {
      try require(!nodes.isEmpty && nodes.count <= 4096, "bounded nodes")
      let ids = Set(nodes.map(\.id))
      try require(ids.count == nodes.count && !ids.contains(""), "unique stable node IDs")
      let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
      var siblings: Set<String> = []
      for node in nodes {
        try require(node.parent.map { ids.contains($0) } ?? true, "missing parent")
        try require(
          node.order >= 0 && siblings.insert((node.parent ?? "<root>") + ":\(node.order)").inserted,
          "sibling order")
        try require(
          vector(node.position, 3) && vector(node.rotation, 4)
            && abs(node.rotation.reduce(0) { $0 + $1 * $1 } - 1) < 0.0002, "node transform")
        var visited: Set<String> = [node.id]
        var parent = node.parent
        while let id = parent {
          try require(visited.insert(id).inserted, "cyclic hierarchy")
          parent = byID[id]?.parent
        }
        if let box = node.box {
          try require(vector(box.size, 3) && box.size.allSatisfy { $0 > 0 }, "positive box")
          try require(
            vector(box.colour, 3) && box.colour.allSatisfy { 0...1 ~= $0 } && box.roughness.isFinite
              && 0...1 ~= box.roughness && box.metallic.isFinite && 0...1 ~= box.metallic,
            "material")
        }
        if let id = node.spriteID {
          try require(
            node.box != nil && !id.isEmpty && captureIDs.insert(id).inserted, "sprite identity")
        }
      }
    }
    let env = Set(environment.nodes.map(\.id))
    let props = Set(stage.nodes.map(\.id))
    let envByID = Dictionary(uniqueKeysWithValues: environment.nodes.map { ($0.id, $0) })
    let propByID = Dictionary(uniqueKeysWithValues: stage.nodes.map { ($0.id, $0) })
    func aligned(_ id: String, nodes: [String: Node]) -> Bool {
      var rotation = simd_quatf(angle: 0, axis: [0, 1, 0])
      var current: String? = id
      while let identity = current, let node = nodes[identity] {
        rotation =
          simd_quatf(
            vector: SIMD4(node.rotation[0], node.rotation[1], node.rotation[2], node.rotation[3]))
          * rotation
        current = node.parent
      }
      return simd_length(rotation.imag) <= 0.00001 && abs(abs(rotation.real) - 1) <= 0.0001
    }
    try require(
      environment.section.pieces.filter { ["opening", "crossing"].contains($0.role) }.allSatisfy {
        aligned($0.node, nodes: envByID)
      } && stage.bindings["shortcutDoor"].map { aligned($0, nodes: propByID) } == true,
      "clipping owners must remain world-aligned")

    let groups =
      environment.floors.map(\.node) + environment.walls.map(\.node)
      + environment.stairs.map(\.node) + [environment.roof, environment.cellarContext]
    try require(
      Set(environment.floors.map(\.level)) == Set(layout.levels.map(\.id))
        && Set(environment.walls.map(\.level)) == Set(layout.levels.map(\.id))
        && Set(environment.stairs.map(\.id)) == Set(layout.stairs.map(\.id)),
      "supported visibility levels/stairs")
    try require(
      Set(groups).count == groups.count
        && groups.allSatisfy { envByID[$0]?.box == nil && envByID[$0] != nil },
      "distinct visibility group nodes")
    try require(environment.section.id == "house", "supported section identity")
    let sealed = Set(environment.section.pieces.map(\.node))
    let floors = environment.openings.map(\.floor)
    let shrouds = environment.openings.map(\.shroud)
    try require(
      Set(floors).count == floors.count && Set(shrouds).count == shrouds.count
        && Set(floors).isDisjoint(with: Set(environment.site).union(sealed)),
      "independent opening floors")
    try require(
      environment.openings.allSatisfy { opening in
        envByID[opening.floor]?.box != nil && envByID[opening.shroud] != nil
          && envByID[opening.shroud]?.box == nil
          && environment.section.pieces.contains(where: {
            $0.node == opening.shroud && $0.role == "opening"
          })
      }, "opening node kinds")
    try require(
      Set(stage.bindings.values).count == stage.bindings.count
        && stage.bindings.values.allSatisfy { propByID[$0] != nil && propByID[$0]?.box == nil },
      "distinct stage role groups")

    let required =
      [environment.roof, environment.cellarContext] + environment.site
      + environment.floors.map(\.node) + environment.walls.map(\.node)
      + environment.stairs.map(\.node) + environment.contexts.map(\.node)
      + environment.wallTops.map(\.node) + environment.section.pieces.map(\.node)
      + environment.openings.flatMap { [$0.shroud, $0.floor] }
    try require(required.allSatisfy { env.contains($0) }, "environment references")
    try require(
      Set(environment.floors.map(\.level)).count == environment.floors.count
        && Set(environment.walls.map(\.level)).count == environment.walls.count
        && Set(environment.stairs.map(\.id)).count == environment.stairs.count, "visibility groups")
    try require(
      Set(environment.section.pieces.map(\.node)).count == environment.section.pieces.count
        && environment.section.pieces.allSatisfy {
          ["exterior", "interior", "crossing", "opening"].contains($0.role) && $0.storey.isFinite
            && bounds($0.minimum, $0.maximum)
        }, "section ownership")
    let owners = Set(environment.section.pieces.map(\.node))
    let site = Set(environment.site)
    let structural = Set(
      [environment.roof] + environment.floors.map(\.node) + environment.walls.map(\.node)
        + environment.stairs.map(\.node))
    for visual in environment.nodes where visual.box != nil {
      var count = 0
      var structuralOwner = false
      var siteOwner = false
      var node: String? = visual.id
      while let id = node {
        if owners.contains(id) { count += 1 }
        structuralOwner = structuralOwner || structural.contains(id)
        siteOwner = siteOwner || site.contains(id)
        node = envByID[id]?.parent
      }
      try require(
        structuralOwner && !siteOwner ? visual.spriteID != nil && count == 1 : count <= 1,
        "sprite structural/cutaway ownership")
    }
    try require(
      environment.contexts.allSatisfy { bounds($0.minimum, $0.maximum) }
        && environment.wallTops.allSatisfy { bounds($0.minimum, $0.maximum) }, "visibility bounds")
    try require(
      vector(environment.section.capColour, 3)
        && environment.section.capColour.allSatisfy { 0...1 ~= $0 }, "cap colour")
    try section(environment.section.definition)
    for wall in environment.wallTops { try section(wall.cut) }
    let roles: Set<String> = [
      "shortcutDoor", "suppliesAvailable", "suppliesRecovered", "healingAvailable", "healingSpent",
      "upperControl", "upperControlLocked", "upperControlOpen", "exitMarker", "exitLocked",
      "exitReady",
    ]
    try require(
      Set(stage.bindings.keys) == roles
        && (Array(stage.bindings.values) + stage.doorways + stage.spriteRoots
          + stage.cleared.map(\.node)).allSatisfy { props.contains($0) },
      "stage role references")
  }
}

struct WorldSpriteIdentity: Component { let id: String }

/// Reusable box-node construction consumes authored data without supplying gameplay behaviour.
@MainActor struct WorldModels {
  let entities: [String: Entity]
  init(
    nodes: [WorldPresentationDefinition.Node], in root: Entity, replacing: [String: Entity] = [:]
  ) {
    var built: [String: Entity] = [:]
    for node in nodes {
      let entity: Entity
      if let existing = replacing[node.id] {
        entity = existing
      } else if let box = node.box {
        let colour = UIColor(
          red: CGFloat(box.colour[0]), green: CGFloat(box.colour[1]), blue: CGFloat(box.colour[2]),
          alpha: 1)
        let material: any Material
        if box.unlit {
          var value = UnlitMaterial()
          value.color = .init(tint: colour)
          material = value
        } else {
          var value = SimpleMaterial(
            color: colour, roughness: .float(box.roughness), isMetallic: false)
          value.metallic = .float(box.metallic)
          material = value
        }
        entity = ModelEntity(
          mesh: .generateBox(size: WorldPresentationDefinition.Bounds.vector(box.size)),
          materials: [material])
      } else {
        entity = Entity()
      }
      entity.name = node.name
      entity.position = WorldPresentationDefinition.Bounds.vector(node.position)
      entity.orientation = simd_quatf(
        vector: SIMD4(node.rotation[0], node.rotation[1], node.rotation[2], node.rotation[3]))
      entity.isEnabled = node.enabled
      if let id = node.spriteID { entity.components.set(WorldSpriteIdentity(id: id)) }
      built[node.id] = entity
    }
    for node in nodes.sorted(by: { $0.order < $1.order }) {
      (node.parent.map { built[$0]! } ?? root).addChild(built[node.id]!)
    }
    entities = built
  }
  func entity(_ id: String) -> Entity { entities[id]! }
  func model(_ id: String) -> ModelEntity { entities[id] as! ModelEntity }
}
