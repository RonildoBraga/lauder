import RealityKit
import Testing

@testable import Lauder

/// Match authored presentation sections to a collision wall, independent of cache indices.
@MainActor
enum HousePresentationFixture {
  static func tops(for index: Int, in root: Entity) throws -> [Entity] {
    let data = WorldPresentationDefinition.shared.environment
    return try entities(
      data.wallTops.filter { contains($0.minimum, $0.maximum, wall: index) }.map(\.node),
      in: root)
  }

  static func bases(for index: Int, in root: Entity) throws -> [Entity] {
    let data = WorldPresentationDefinition.shared.environment
    return try entities(
      data.section.pieces.filter {
        $0.role == "exterior" && $0.minimum[1] >= -0.001 && $0.maximum[1] <= 0.281
          && contains($0.minimum, $0.maximum, wall: index)
      }.map(\.node), in: root)
  }

  private static func contains(_ low: [Float], _ high: [Float], wall index: Int) -> Bool {
    let wall = DungeonLayout.groundWalls[index].bounds
    return low[0] >= wall.minimum.x - 0.001 && high[0] <= wall.maximum.x + 0.001
      && low[2] >= wall.minimum.y - 0.001 && high[2] <= wall.maximum.y + 0.001
  }

  private static func entities(_ ids: [String], in root: Entity) throws -> [Entity] {
    try #require(!ids.isEmpty, "The authored wall must retain presentation coverage")
    let nodes = WorldPresentationDefinition.shared.environment.nodes
    return try ids.map { id in
      let node = try #require(nodes.first { $0.id == id })
      return try #require(root.findEntity(named: node.name))
    }
  }
}
