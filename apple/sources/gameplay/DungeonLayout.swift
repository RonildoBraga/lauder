import simd

/// One small outdoor site and one house. Rules and presentation share all distances in metres.
enum DungeonLayout {
  enum Level: Int, CaseIterable, Sendable {
    case cellar = -1
    case ground = 0
    case upper = 1
  }

  struct Wall: Sendable {
    enum Role: Sendable { case shell, partition, perimeter }
    let bounds: PartyMotion.Box
    let height: Float
    var role: Role = .shell
  }

  struct Storey: Sendable {
    let id: Level
    let elevation: Float
    let floors: [PartyMotion.Box]
    let walls: [Wall]
  }

  struct Stair: Sendable {
    let id: Int
    let from: Level
    let to: Level
    let start: SIMD2<Float>
    let end: SIMD2<Float>
    let width: Float

    var direction: SIMD2<Float> { simd_normalize(end - start) }
    var length: Float { simd_distance(start, end) }
    var corridor: PartyMotion.Box {
      let side = SIMD2<Float>(abs(direction.y), abs(direction.x)) * width / 2
      return .init(minimum: simd_min(start, end) - side, maximum: simd_max(start, end) + side)
    }
    var collision: [PartyMotion.Box] {
      // All prototype stairs are aligned with Z. A smooth ramp is enclosed by real side walls.
      let b = corridor
      return [
        box(b.minimum.x - 0.3, b.minimum.y - 0.8, b.minimum.x, b.maximum.y + 0.8),
        box(b.maximum.x, b.minimum.y - 0.8, b.maximum.x + 0.3, b.maximum.y + 0.8),
        box(b.minimum.x, b.minimum.y - 1.1, b.maximum.x, b.minimum.y - 0.8),
        box(b.minimum.x, b.maximum.y + 0.8, b.maximum.x, b.maximum.y + 1.1),
      ]
    }
    func progress(at position: SIMD2<Float>) -> Float {
      simd_dot(position - start, direction) / length
    }
    func elevation(at position: SIMD2<Float>) -> Float {
      let t = min(1, max(0, progress(at: position)))
      return level(from).elevation + (level(to).elevation - level(from).elevation) * t
    }
    func entry(from level: Level, at position: SIMD2<Float>, movement: SIMD2<Float>) -> Bool {
      guard level == from || level == to else { return false }
      let endpoint = level == from ? start : end
      let towards = level == from ? direction : -direction
      let offset = position - endpoint
      let side = SIMD2<Float>(-direction.y, direction.x)
      return abs(simd_dot(offset, direction)) <= 0.5
        && abs(simd_dot(offset, side)) <= width / 2 - DuelArena.radius - 0.025
        && simd_length(movement) > Movement.deadZone
        // A screen-cardinal input is 45 degrees from these world-aligned stairs. Accept
        // that ordinary approach with a small steering margin, keeping inward intent dominant.
        && simd_dot(simd_normalize(movement), towards) > 0.65
    }
  }

  struct Encounter: Sendable {
    let id: Int
    let level: Level
    let home: SIMD2<Float>
    let activation: PartyMotion.Box
    let leash: Float
    let firstAttack: DuelAction.Kind
  }

  struct Doorway: Sendable {
    let name: String
    let centre: SIMD2<Float>
    let width: Float
    let alongX: Bool
    var spaces: [String] = []
  }

  private static var authored: WorldDefinition.Layout { WorldDefinition.shared.layout }
  static let siteBounds = WorldDefinition.rect(authored.siteBounds)
  static let buildingBounds = WorldDefinition.rect(authored.buildingBounds)
  /// Interior membership is spatial and per floor; an outdoor upper walkway is not a room.
  static let interiorVolumes: [(level: Level, bounds: PartyMotion.Box)] =
    authored.interiorVolumes.map {
      (Level(rawValue: $0.level)!, WorldDefinition.rect($0.bounds))
    }

  static func interiorContains(_ position: SIMD2<Float>, level: Level) -> Bool {
    interiorVolumes.contains { $0.level == level && $0.bounds.contains(position) }
  }

  /// A doorway-exposed body is visible before it can start a new attack from the threshold.
  /// Only an already exposed guard supplies retention while completing its lateral approach.
  static func isExposedAtExteriorDoor(
    _ position: SIMD2<Float>, level: Level, retention: Float = 0
  ) -> Bool {
    guard level == .ground else { return false }
    return doorways.contains { doorway in
      guard doorway.spaces.contains("outdoors") else { return false }
      let offset = position - doorway.centre
      let across = doorway.alongX ? offset.x : offset.y
      let depth = doorway.alongX ? offset.y : offset.x
      return abs(across) <= doorway.width / 2 - DuelArena.radius + retention
        && abs(depth) <= DuelArena.radius + PartyMotion.skin + retention
    }
  }
  static let heroSpawn = WorldDefinition.point(authored.anchors.heroSpawn)
  static let firstEntry = WorldDefinition.point(authored.anchors.firstEntry)
  static let secondEntry = WorldDefinition.point(authored.anchors.secondEntry)
  static let suppliesLevel = Level(rawValue: authored.anchorLevels.supplies)!
  static let healingLevel = Level(rawValue: authored.anchorLevels.healing)!
  static let exitLevel = Level(rawValue: authored.anchorLevels.exit)!
  static let healingPosition = WorldDefinition.point(authored.anchors.healingPosition)
  static let healingArea = WorldDefinition.rect(authored.areas.healingArea)
  static let suppliesPosition = WorldDefinition.point(authored.anchors.suppliesPosition)
  static let suppliesArea = WorldDefinition.rect(authored.areas.suppliesArea)
  static let shortcutOpening = WorldDefinition.rect(authored.areas.shortcutOpening)
  static let exitArea = WorldDefinition.rect(authored.areas.exitArea)
  static let exitPosition = WorldDefinition.point(authored.anchors.exitPosition)
  static let shortcutControl = WorldDefinition.point(authored.anchors.shortcutControl)

  static let stairs = authored.stairs.map(\.runtime)
  /// Floor patches, including their stair openings, are authored by the checked level export.
  static let levels = authored.levels.map(\.runtime)
  static func level(_ id: Level) -> Storey { levels.first { $0.id == id }! }
  static var floors: [PartyMotion.Box] { level(.ground).floors }
  static var walls: [Wall] { level(.ground).walls }
  static var groundWalls: [Wall] { walls }
  static let encounters = authored.encounters.map(\.runtime)
  static let shortcutGate = authored.gate.runtime
  static let doorways = authored.doorways.map(\.runtime)

  static func obstacles(shortcutOpen: Bool, level id: Level = .ground) -> [PartyMotion.Box] {
    var result = level(id).walls.map(\.bounds)
    if id == .ground, !shortcutOpen { result.append(shortcutGate.bounds) }
    // Floor holes/undersides are solid until an explicit legal stair entry changes the context.
    for stair in stairs where stair.from == id || stair.to == id {
      result.append(stair.corridor)
    }
    return result
  }

  private static func box(_ x0: Float, _ z0: Float, _ x1: Float, _ z1: Float) -> PartyMotion.Box {
    PartyMotion.Box(minimum: [x0, z0], maximum: [x1, z1])
  }

}
