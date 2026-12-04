import Foundation
import Testing
import simd

@testable import Lauder

struct WorldDefinitionTests {
  private func resource() throws -> URL {
    try #require(Bundle.main.url(forResource: "house-level", withExtension: "json"))
  }
  private func object() throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Data(contentsOf: resource())) as? [String: Any])
  }
  private func changed(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var data = try object()
    edit(&data)
    return try JSONSerialization.data(withJSONObject: data, options: [.sortedKeys])
  }

  @Test func exportedHouseRetainsReviewedLayoutAndExistingAccessors() throws {
    let world = try WorldDefinition.load(url: resource())
    #expect(world.version == 2 && world.id == "house")
    #expect(world.layout.levels.map(\.id) == [0])
    #expect(world.layout.levels.count == 1 && world.layout.stairs.isEmpty)
    #expect(world.layout.doorways.count == 4 && world.layout.encounters.count == 2)
    // These are migration receipts for the reviewed house, not runtime fallback coordinates.
    #expect(DungeonLayout.heroSpawn == [5, 9])
    #expect(DungeonLayout.level(.ground).elevation == 0)
    #expect(DungeonLayout.suppliesPosition == [-15.5, 0])
    #expect(DungeonLayout.suppliesLevel == .ground)
    #expect(DungeonLayout.healingPosition == [-8, -5.5])
    #expect(DungeonLayout.healingLevel == .ground)
    #expect(DungeonLayout.exitPosition == [-22.5, -9.5])
    #expect(DungeonLayout.shortcutControl == [-8, -5])
    #expect(DungeonLayout.groundWalls.count == 13)
    for raw in world.layout.levels {
      let level = try #require(DungeonLayout.Level(rawValue: raw.id))
      let actual = DungeonLayout.level(level)
      #expect(actual.floors.count == raw.floors.count && actual.walls.count == raw.walls.count)
      for (floor, exported) in zip(actual.floors, raw.floors) {
        #expect(floor.minimum == WorldDefinition.rect(exported).minimum)
        #expect(floor.maximum == WorldDefinition.rect(exported).maximum)
      }
      for (wall, exported) in zip(actual.walls, raw.walls) {
        #expect(wall.bounds.minimum == exported.runtime.bounds.minimum)
        #expect(wall.bounds.maximum == exported.runtime.bounds.maximum)
        #expect(wall.height == exported.height)
      }
    }
  }

  @Test func importedDoorRulesAndGroundOnlyMembershipKeepTheirExistingBehaviour() throws {
    _ = try WorldDefinition.load(url: resource())
    #expect(!DungeonLayout.interiorContains([5, 9], level: .ground))
    #expect(DungeonLayout.interiorContains([-2, 1.2], level: .ground))
    #expect(!DungeonLayout.interiorContains([-2, 1.2], level: .cellar))
    #expect(!DungeonLayout.interiorContains([-2, 1.2], level: .upper))
    #expect(DungeonLayout.isExposedAtExteriorDoor([1.62, 0.75], level: .ground))
    #expect(!DungeonLayout.isExposedAtExteriorDoor([1.3, 0.75], level: .ground))
    #expect(DungeonLayout.stairs.isEmpty)
    #expect(
      DungeonLayout.obstacles(shortcutOpen: false).count
        == DungeonLayout.obstacles(shortcutOpen: true).count + 1)
  }

  @Test func oneContinuousGroundFloorFillsBothRetiredStairOpenings() throws {
    let world = try WorldDefinition.load(url: resource())
    let ground = try #require(world.layout.levels.first)
    #expect(world.layout.levels.count == 1 && ground.id == 0 && ground.elevation == 0)
    #expect(world.layout.interiorVolumes.count == 1)
    #expect(world.layout.interiorVolumes.first?.bounds == world.layout.buildingBounds)
    let site = world.layout.siteBounds
    let area = (site[2] - site[0]) * (site[3] - site[1])
    let floorArea = ground.floors.reduce(Float(0)) { $0 + ($1[2] - $1[0]) * ($1[3] - $1[1]) }
    #expect(abs(floorArea - area) < 0.001)
    let space = DuelSpace.house(shortcutOpen: true)
    for z: Float in [-1, -2, -3] {
      #expect(space.collision(at: .init()).canTraverse(from: [-0.5, z], to: [1.4, z]))
      #expect(space.collision(at: .init()).canTraverse(from: [-16.5, z], to: [-13.5, z]))
    }
  }

  @Test func malformedDefinitionsFailWithoutChangingTheLoadedWorld() throws {
    let before = DungeonLayout.heroSpawn
    let mutations: [(inout [String: Any]) -> Void] = [
      { $0["version"] = 3 },
      { $0["id"] = "unknown-world" },
      { data in
        var layout = data["layout"] as! [String: Any]
        layout["spaces"] = ["outdoors", "outdoors"]
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var levels = layout["levels"] as! [[String: Any]]
        levels.append(levels[0])
        layout["levels"] = levels
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var doors = layout["doorways"] as! [[String: Any]]
        doors[0]["spaces"] = ["outdoors", "missing-room"]
        layout["doorways"] = doors
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        layout["stairs"] = [
          [
            "id": 0, "from": 0, "to": 1, "start": [0.8, -0.5],
            "end": [0.8, -4], "width": 1.8,
          ]
        ]
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        layout["levels"] = []
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var levels = layout["levels"] as! [[String: Any]]
        levels[0]["floors"] = [[-30, -12, 10, 14]]
        layout["levels"] = levels
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var gate = layout["gate"] as! [String: Any]
        gate["bounds"] = [0, 0, 1, 1]
        layout["gate"] = gate
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var anchors = layout["anchors"] as! [String: Any]
        anchors["heroSpawn"] = [2.15, -3]
        layout["anchors"] = anchors
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var anchors = layout["anchors"] as! [String: Any]
        anchors.removeValue(forKey: "suppliesPosition")
        layout["anchors"] = anchors
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var levels = layout["anchorLevels"] as! [String: Any]
        levels["supplies"] = 2
        layout["anchorLevels"] = levels
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var areas = layout["areas"] as! [String: Any]
        areas["suppliesArea"] = [-10.7, -4.7, -9.3, -3.3]
        layout["areas"] = areas
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var anchors = layout["anchors"] as! [String: Any]
        var areas = layout["areas"] as! [String: Any]
        anchors["healingPosition"] = [-6.15, -5]
        areas["healingArea"] = [-6.5, -5.5, -5.8, -4.5]
        layout["anchors"] = anchors
        layout["areas"] = areas
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var encounters = layout["encounters"] as! [[String: Any]]
        encounters[0]["firstAttack"] = "shoot"
        layout["encounters"] = encounters
        data["layout"] = layout
      },
    ]
    for mutation in mutations {
      let data = try changed(mutation)
      #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: data) }
      #expect(DungeonLayout.heroSpawn == before)
    }
  }

  @Test func layoutReaderHasNoPresentationOrWorkingDirectoryDependency() throws {
    let data = try changed { $0["presentation"] = ["notDecodedByLayout": true] }
    let world = try WorldDefinition.load(data: data)
    #expect(world.layout.anchors.heroSpawn == [5, 9])
    let absent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(url: absent) }
    for text in ["null", "{}", "{bad-json}"] {
      #expect(throws: WorldDefinition.Failure.self) {
        try WorldDefinition.load(data: Data(text.utf8))
      }
    }
  }
}
