import Foundation
import RealityKit
import Testing
import simd

@testable import Lauder

struct WorldPresentationTests {
  private func document() throws -> [String: Any] {
    let url = try #require(Bundle.main.url(forResource: "house-level", withExtension: "json"))
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
  }
  private func changed(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var root = try document()
    var presentation = root["presentation"] as! [String: Any]
    edit(&presentation)
    root["presentation"] = presentation
    return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
  }
  private func environment(_ edit: @escaping (inout [String: Any]) -> Void)
    -> (inout [String: Any]) -> Void
  {
    { presentation in
      var value = presentation["environment"] as! [String: Any]
      edit(&value)
      presentation["environment"] = value
    }
  }

  @Test func removingAnExteriorWallOwnerIsRejectedBeforeCutawayConstruction() throws {
    let target = try #require(
      WorldPresentationDefinition.shared.environment.wallTops.first { $0.building && $0.exterior }
    ).node
    let data = try changed(
      environment { env in
        var section = env["section"] as! [String: Any]
        var pieces = section["pieces"] as! [[String: Any]]
        pieces.removeAll { $0["node"] as? String == target }
        section["pieces"] = pieces
        env["section"] = section
      })
    #expect(throws: WorldPresentationDefinition.Failure.self) {
      try WorldPresentationDefinition.load(data: data)
    }
  }

  @Test func aStructuralWallCannotLoseItsSpriteAndFallBackToNativeRendering() throws {
    let target = try #require(
      WorldPresentationDefinition.shared.environment.wallTops.first { $0.building && $0.exterior }
    ).node
    let data = try changed(
      environment { env in
        var nodes = env["nodes"] as! [[String: Any]]
        for index in nodes.indices
        where nodes[index]["id"] as? String == target {
          nodes[index]["spriteID"] = NSNull()
        }
        env["nodes"] = nodes
      })
    #expect(throws: WorldPresentationDefinition.Failure.self) {
      try WorldPresentationDefinition.load(data: data)
    }
  }

  @Test func aStructuralPartCannotAcquireAnOverlappingAncestorSectionOwner() throws {
    let root = try document()
    let presentation = root["presentation"] as! [String: Any]
    let env = presentation["environment"] as! [String: Any]
    let nodes = env["nodes"] as! [[String: Any]]
    let part = try #require(nodes.first { $0["name"] as? String == "environment.roof.part0" })
    let group = try #require(part["parent"] as? String)
    let identity = try #require(part["id"] as? String)
    let section = env["section"] as! [String: Any]
    let pieces = section["pieces"] as! [[String: Any]]
    var duplicate = try #require(pieces.first { $0["node"] as? String == identity })
    #expect(!pieces.contains { $0["node"] as? String == group })
    _ = try WorldPresentationDefinition.load(data: JSONSerialization.data(withJSONObject: root))
    duplicate["node"] = group
    let data = try changed(
      environment { env in
        var section = env["section"] as! [String: Any]
        var pieces = section["pieces"] as! [[String: Any]]
        pieces.append(duplicate)
        section["pieces"] = pieces
        env["section"] = section
      })
    #expect(throws: WorldPresentationDefinition.Failure.self) {
      try WorldPresentationDefinition.load(data: data)
    }
  }

  @Test func invalidHierarchyCannotCreateCyclesOrDropAuthoredParents() throws {
    let edits: [(inout [String: Any]) -> Void] = [
      environment { env in
        var nodes = env["nodes"] as! [[String: Any]]
        nodes[0]["parent"] = "missing-parent"
        env["nodes"] = nodes
      },
      environment { env in
        var nodes = env["nodes"] as! [[String: Any]]
        nodes[0]["parent"] = nodes[0]["id"]
        env["nodes"] = nodes
      },
      environment { env in
        var nodes = env["nodes"] as! [[String: Any]]
        nodes[0]["parent"] = nodes[1]["id"]
        nodes[1]["parent"] = nodes[0]["id"]
        env["nodes"] = nodes
      },
      environment { env in
        var nodes = env["nodes"] as! [[String: Any]]
        nodes[0]["id"] = nodes[1]["id"]
        env["nodes"] = nodes
      },
    ]
    for edit in edits {
      let data = try changed(edit)
      #expect(throws: WorldPresentationDefinition.Failure.self) {
        try WorldPresentationDefinition.load(data: data)
      }
    }
  }

  @Test func cutawayBoundsAndRolesMustRemainUsableBeforeGeometryIsConstructed() throws {
    let edits: [(inout [String: Any]) -> Void] = [
      environment { env in
        var sealed = env["section"] as! [String: Any]
        var section = sealed["definition"] as! [String: Any]
        var maximum = section["maximum"] as! [Double]
        maximum[0] = (section["minimum"] as! [Double])[0]
        section["maximum"] = maximum
        sealed["definition"] = section
        env["section"] = sealed
      },
      environment { env in
        var sealed = env["section"] as! [String: Any]
        var pieces = sealed["pieces"] as! [[String: Any]]
        pieces[0]["role"] = "transparent-room"
        sealed["pieces"] = pieces
        env["section"] = sealed
      },
      environment { env in
        var sealed = env["section"] as! [String: Any]
        var pieces = sealed["pieces"] as! [[String: Any]]
        var minimum = pieces[0]["minimum"] as! [Double]
        minimum[0] = (pieces[0]["maximum"] as! [Double])[0] + 1
        pieces[0]["minimum"] = minimum
        sealed["pieces"] = pieces
        env["section"] = sealed
      },
      environment { env in
        var sealed = env["section"] as! [String: Any]
        var pieces = sealed["pieces"] as! [[String: Any]]
        pieces[0]["node"] = "missing-cutaway-piece"
        sealed["pieces"] = pieces
        env["section"] = sealed
      },
    ]
    for edit in edits {
      let data = try changed(edit)
      #expect(throws: WorldPresentationDefinition.Failure.self) {
        try WorldPresentationDefinition.load(data: data)
      }
    }
  }

  @Test func visibilityReferencesCannotAliasFloorsOrChangeTheirRequiredTypes() throws {
    let edits: [(inout [String: Any]) -> Void] = [
      environment { env in
        var groups = env["floors"] as! [[String: Any]]
        groups[0]["level"] = 99
        env["floors"] = groups
      },
      environment { env in
        var groups = env["floors"] as! [[String: Any]]
        groups.removeLast()
        env["floors"] = groups
      },
      environment { env in
        var groups = env["floors"] as! [[String: Any]]
        groups.append(groups[0])
        env["floors"] = groups
      },
      environment { env in env["roof"] = (env["floors"] as! [[String: Any]])[0]["node"] },
      environment { env in
        var openings = env["openings"] as! [[String: Any]]
        openings[0]["floor"] = env["roof"]
        env["openings"] = openings
      },
      environment { env in
        let floor = (env["nodes"] as! [[String: Any]]).first {
          ($0["name"] as? String)?.hasSuffix(".inside") == true
        }!
        var openings = env["openings"] as! [[String: Any]]
        openings[0]["floor"] = floor["id"]
        env["openings"] = openings
      },
    ]
    for edit in edits {
      let data = try changed(edit)
      #expect(throws: WorldPresentationDefinition.Failure.self) {
        try WorldPresentationDefinition.load(data: data)
      }
    }
  }

  @Test func stageStateRolesCannotShareOneEntityOrReplaceABoxWithAnEmptyGroup() throws {
    for useBox in [false, true] {
      let data = try changed { presentation in
        var stage = presentation["stage"] as! [String: Any]
        var bindings = stage["bindings"] as! [String: String]
        if useBox {
          let box = (stage["nodes"] as! [[String: Any]]).first { $0["box"] is [String: Any] }!
          bindings["shortcutDoor"] = box["id"] as? String
        } else {
          bindings["healingSpent"] = bindings["healingAvailable"]
        }
        stage["bindings"] = bindings
        presentation["stage"] = stage
      }
      #expect(throws: WorldPresentationDefinition.Failure.self) {
        try WorldPresentationDefinition.load(data: data)
      }
    }
  }

  @MainActor @Test func localParentTransformsAndStableCaptureIDsSurviveAssembly() throws {
    let box = WorldPresentationDefinition.Box(
      size: [2, 1, 0.5], colour: [0.2, 0.4, 0.6],
      unlit: false, roughness: 1, metallic: 0)
    let turn = simd_quatf(angle: .pi / 2, axis: [0, 1, 0]).vector
    let nodes: [WorldPresentationDefinition.Node] = [
      .init(
        id: "child", name: "", parent: "owner", order: 0, position: [1, 0, 0],
        rotation: [0, 0, 0, 1], enabled: false, box: box, spriteID: "stable-surface"),
      .init(
        id: "owner", name: "authored-owner", parent: nil, order: 0, position: [3, 2, -4],
        rotation: [turn.x, turn.y, turn.z, turn.w], enabled: true, box: nil, spriteID: nil),
    ]
    let root = Entity()
    let retained = Entity()
    let world = WorldModels(nodes: nodes, in: root, replacing: ["owner": retained])
    let child = world.model("child")
    #expect(world.entity("owner") === retained && child.parent === retained)
    #expect(simd_distance(child.position(relativeTo: root), [3, 2, -5]) < 0.00001)
    #expect(simd_distance(child.visualBounds(relativeTo: root).extents, [0.5, 1, 2]) < 0.00001)
    #expect(child.name.isEmpty && !child.isEnabled)
    #expect(child.components[WorldSpriteIdentity.self]?.id == "stable-surface")
  }

  @MainActor @Test func actualImportedSceneKeepsSealedOwnershipAndSpriteCoverage() throws {
    let data = try JSONSerialization.data(withJSONObject: document(), options: [.sortedKeys])
    let definition = try WorldPresentationDefinition.load(data: data)
    #expect(Set(definition.environment.floors.map(\.level)) == [0])
    #expect(Set(definition.environment.walls.map(\.level)) == [0])
    #expect(Set(definition.environment.stairs.map(\.id)) == Set(DungeonLayout.stairs.map(\.id)))
    #if DEBUG
      let stage = DuelStage()
      #expect(stage.sectionValidationErrors.isEmpty)
      let ids = stage.houseSpriteSnapshot.boxes.map(\.id)
      #expect(!ids.isEmpty && Set(ids).count == ids.count && ids.allSatisfy { !$0.isEmpty })
      #expect(ids.contains("environment.section.house.cap"))
    #endif
  }

  @Test func windowShroudsAreNotDoorwaysAndDoNotCreateFloorCues() throws {
    let data = WorldPresentationDefinition.shared.environment
    let doors = Set(data.openings.map(\.shroud))
    let windows = data.section.pieces.filter { $0.role == "opening" && !doors.contains($0.node) }
    #expect(windows.count == 2)
    #expect(
      data.openings.count == DungeonLayout.doorways.filter { $0.spaces.contains("outdoors") }.count)
    for window in windows {
      #expect(window.minimum[1] == 1.1 && window.maximum[1] == 1.9)
      #expect(!data.openings.contains { $0.shroud == window.node || $0.floor == window.node })
      let centre = SIMD2<Float>(
        (window.minimum[0] + window.maximum[0]) / 2,
        (window.minimum[2] + window.maximum[2]) / 2)
      #expect(!DungeonLayout.isExposedAtExteriorDoor(centre, level: .ground))
      let node = try #require(data.nodes.first { $0.id == window.node })
      let seal = try #require(node.box)
      #expect(seal.unlit && !node.enabled && node.spriteID == nil)
    }
  }
  @Test func rotatedOpeningAndGateOwnersCannotReachTheAxisAlignedClipper() throws {
    for domain in ["environment", "stage"] {
      let data = try changed { presentation in
        var part = presentation[domain] as! [String: Any]
        let id: String
        if domain == "environment" {
          id = (part["openings"] as! [[String: Any]])[0]["shroud"] as! String
        } else {
          id = (part["bindings"] as! [String: String])["shortcutDoor"]!
        }
        var nodes = part["nodes"] as! [[String: Any]]
        let index = nodes.firstIndex { $0["id"] as? String == id }!
        nodes[index]["rotation"] = [0.0, sqrt(0.5), 0.0, sqrt(0.5)]
        part["nodes"] = nodes
        presentation[domain] = part
      }
      #expect(throws: WorldPresentationDefinition.Failure.self) {
        try WorldPresentationDefinition.load(data: data)
      }
    }
  }

}
