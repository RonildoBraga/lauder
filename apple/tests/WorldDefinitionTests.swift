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
    #expect(world.layout.levels.map(\.id) == [0, 1, -1])
    #expect(world.layout.levels.count == 3 && world.layout.stairs.count == 2)
    #expect(world.layout.doorways.count == 4 && world.layout.encounters.count == 2)
    // These are migration receipts for the reviewed house, not runtime fallback coordinates.
    #expect(DungeonLayout.heroSpawn == [5, 9])
    #expect(DungeonLayout.level(.ground).elevation == 0)
    #expect(DungeonLayout.level(.upper).elevation == 3)
    #expect(DungeonLayout.level(.cellar).elevation == -3)
    #expect(DungeonLayout.suppliesPosition == [-12.5, -4])
    #expect(DungeonLayout.suppliesLevel == .cellar)
    #expect(DungeonLayout.healingPosition == [-10, -4])
    #expect(DungeonLayout.healingLevel == .upper)
    #expect(DungeonLayout.exitPosition == [-22.5, -9.5])
    #expect(
      DungeonLayout.stairs[0].start == [0.8, -0.5] && DungeonLayout.stairs[0].end == [0.8, -4])
    #expect(
      DungeonLayout.stairs[1].start == [-15, -0.2] && DungeonLayout.stairs[1].end == [-15, -5])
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

  @Test func importedDoorAndStairRulesKeepTheirExistingBehaviour() throws {
    _ = try WorldDefinition.load(url: resource())
    #expect(!DungeonLayout.interiorContains([5, 9], level: .ground))
    #expect(DungeonLayout.interiorContains([-2, 1.2], level: .ground))
    #expect(DungeonLayout.interiorContains([-12.5, -4], level: .cellar))
    #expect(DungeonLayout.isExposedAtExteriorDoor([1.62, 0.75], level: .ground))
    #expect(!DungeonLayout.isExposedAtExteriorDoor([1.3, 0.75], level: .ground))
    let up = DungeonLayout.stairs[0]
    #expect(up.entry(from: .ground, at: up.start, movement: [0, -1]))
    #expect(!up.entry(from: .ground, at: up.start, movement: [0, 1]))
    #expect(abs(up.elevation(at: (up.start + up.end) / 2) - 1.5) < 0.00001)
    let down = DungeonLayout.stairs[1]
    #expect(abs(down.elevation(at: (down.start + down.end) / 2) + 1.5) < 0.00001)
    #expect(
      DungeonLayout.obstacles(shortcutOpen: false).count
        == DungeonLayout.obstacles(shortcutOpen: true).count + 1)
  }

  @Test func alignedStoreysShareAnExteriorFootprintAndKeepStairOpenings() throws {
    let world = try WorldDefinition.load(url: resource())
    let bounds = world.layout.buildingBounds
    #expect(world.layout.interiorVolumes.allSatisfy { $0.bounds == bounds })
    let area = (bounds[2] - bounds[0]) * (bounds[3] - bounds[1])
    let upper = try #require(world.layout.levels.first { $0.id == 1 })
    let cellar = try #require(world.layout.levels.first { $0.id == -1 })
    let ground = try #require(world.layout.levels.first { $0.id == 0 })
    let north = try #require(ground.walls.first { $0.bounds[3] == bounds[1] })
    let south = try #require(ground.walls.first { $0.bounds[1] == bounds[3] })
    let west = try #require(ground.walls.first { $0.bounds[2] == bounds[0] })
    let east = try #require(ground.walls.first { $0.bounds[0] == bounds[2] })
    let expectedShell = [
      north.bounds, south.bounds,
      [west.bounds[0], north.bounds[1], bounds[0], south.bounds[3]],
      [bounds[2], north.bounds[1], east.bounds[2], south.bounds[3]],
    ]
    let upperStair = try #require(world.layout.stairs.first { $0.to == 1 })
    let hole = upperStair.width * abs(upperStair.end[1] - upperStair.start[1])
    func floorArea(_ level: WorldDefinition.Storey) -> Float {
      level.floors.reduce(0) { $0 + ($1[2] - $1[0]) * ($1[3] - $1[1]) }
    }
    #expect(abs(floorArea(upper) - (area - hole)) < 0.0001)
    #expect(abs(floorArea(cellar) - area) < 0.0001)
    for storey in [upper, cellar] {
      let walls = storey.walls.filter { $0.role == "shell" }.map(\.bounds)
      #expect(walls.count == 4)
      for expected in expectedShell {
        #expect(
          walls.contains { actual in
            zip(actual, expected).allSatisfy { abs($0 - $1) < 0.00002 }
          })
      }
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
        levels[1]["id"] = 0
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
        var stairs = layout["stairs"] as! [[String: Any]]
        stairs[0]["end"] = [1.1, -4]
        layout["stairs"] = stairs
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var stairs = layout["stairs"] as! [[String: Any]]
        stairs[0]["id"] = 4
        layout["stairs"] = stairs
        data["layout"] = layout
      },
      { data in
        var layout = data["layout"] as! [String: Any]
        var levels = layout["levels"] as! [[String: Any]]
        levels[0]["floors"] = [layout["siteBounds"]!]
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
        anchors["healingPosition"] = [0.8, -2]
        areas["healingArea"] = [0.2, -2.6, 1.4, -1.4]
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
