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

  static let siteBounds = box(-24, -12, 10, 14)
  static let buildingBounds = box(-18, -7, 2, 2)
  /// Interior membership is spatial and per floor; an outdoor upper walkway is not a room.
  static let interiorVolumes: [(level: Level, bounds: PartyMotion.Box)] = [
    (.ground, buildingBounds), (.upper, box(-6, -5, 2, 2)), (.cellar, box(-18, -7, -11, 1)),
  ]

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
  static let heroSpawn = SIMD2<Float>(5, 9)
  static let firstEntry = SIMD2<Float>(0, 1.2)
  static let secondEntry = SIMD2<Float>(-11.5, -1.8)
  static let healingLevel: Level = .cellar
  static let exitLevel: Level = .ground
  static let healingPosition = SIMD2<Float>(-12.5, -4)
  static let healingArea = box(-13.2, -4.7, -11.8, -3.3)
  static let shortcutOpening = box(-17.4, -4.2, -16.3, -1.8)
  static let exitArea = box(-23.5, -10.5, -21.5, -8.5)
  static let exitPosition = SIMD2<Float>(-22.5, -9.5)
  static let upperDiscovery = SIMD2<Float>(-3.5, -1.5)

  static let stairs: [Stair] = [
    Stair(id: 0, from: .ground, to: .upper, start: [0.8, -0.5], end: [0.8, -4], width: 1.8),
    Stair(id: 1, from: .ground, to: .cellar, start: [-15, -0.2], end: [-15, -5], width: 1.8),
  ]

  /// Floor slabs have real stair openings; they are not hidden colliders or fake painted holes.
  static let levels: [Storey] = [
    Storey(
      id: .ground, elevation: 0,
      floors: sections(of: siteBounds, excluding: stairs[1].corridor), walls: groundWalls),
    Storey(
      id: .upper, elevation: 3,
      floors: sections(of: box(-6, -5, 2, 2), excluding: stairs[0].corridor),
      walls: enclosure(box(-6, -5, 2, 2))),
    Storey(
      id: .cellar, elevation: -3, floors: [box(-18, -7, -11, 1)],
      walls: enclosure(box(-18, -7, -11, 1))),
  ]

  static func level(_ id: Level) -> Storey { levels.first { $0.id == id }! }

  // Ground aliases keep contact/warning geometry consumers on the shared definition.
  static var floors: [PartyMotion.Box] { level(.ground).floors }
  static var walls: [Wall] { level(.ground).walls }

  static let encounters: [Encounter] = [
    Encounter(
      id: 0, level: .ground, home: [-2, -1.5], activation: box(-5.6, -4.6, 1.6, 1.6),
      leash: 5.5, firstAttack: .sweep),
    Encounter(
      id: 1, level: .ground, home: [-12.75, -3], activation: box(-14, -6.6, -11.4, 0.6),
      leash: 5.5, firstAttack: .thrust),
  ]

  static let groundWalls: [Wall] = [
    // The site has open routes around both sides of the house, bounded by low perimeter walls.
    wall(-24.3, -12.3, -24, 14.3, height: 0.6, role: .perimeter),
    wall(10, -12.3, 10.3, 14.3, height: 0.6, role: .perimeter),
    wall(-24, -12.3, 10, -12, height: 0.6, role: .perimeter),
    wall(-24, 14, 10, 14.3, height: 0.6, role: .perimeter),
    // A realistic outer shell with an east entrance and west service door.
    wall(-18, -7.3, 2, -7), wall(-18, 2, 2, 2.3),
    wall(2, -7, 2.3, -0.5),
    wall(-18.3, -7, -18, -4.5), wall(-18.3, -1.5, -18, 2),
    // Three broad rooms connected through generous openings, not a maze corridor.
    wall(-6.3, -7, -6, -3, role: .partition), wall(-6.3, -0.5, -6, 2, role: .partition),
    wall(-11, -7, -10.7, -3, role: .partition), wall(-11, -0.5, -10.7, 2, role: .partition),
  ]

  static let shortcutGate = Wall(bounds: box(-18.3, -4.5, -18, -1.5), height: 2.3)
  static let doorways: [Doorway] = [
    Doorway(
      name: "house-entrance", centre: [2, 0.75], width: 2.5, alongX: false,
      spaces: ["outdoors", "workshop"]),
    Doorway(
      name: "hall", centre: [-6.15, -1.75], width: 2.5, alongX: false, spaces: ["workshop", "hall"]),
    Doorway(
      name: "living-room", centre: [-10.85, -1.75], width: 2.5, alongX: false,
      spaces: ["hall", "service"]),
    Doorway(
      name: "service-shortcut", centre: [-18.15, -3], width: 3, alongX: false,
      spaces: ["service", "outdoors"]),
  ]

  static func obstacles(shortcutOpen: Bool, level id: Level = .ground) -> [PartyMotion.Box] {
    var result = level(id).walls.map(\.bounds)
    if id == .ground, !shortcutOpen { result.append(shortcutGate.bounds) }
    // Floor holes/undersides are solid until an explicit legal stair entry changes the context.
    for stair in stairs where stair.from == id || stair.to == id {
      result.append(stair.corridor)
    }
    return result
  }

  private static func enclosure(_ b: PartyMotion.Box) -> [Wall] {
    [
      wall(b.minimum.x - 0.3, b.minimum.y - 0.3, b.minimum.x, b.maximum.y + 0.3),
      wall(b.maximum.x, b.minimum.y - 0.3, b.maximum.x + 0.3, b.maximum.y + 0.3),
      wall(b.minimum.x, b.minimum.y - 0.3, b.maximum.x, b.minimum.y),
      wall(b.minimum.x, b.maximum.y, b.maximum.x, b.maximum.y + 0.3),
    ]
  }

  private static func sections(of b: PartyMotion.Box, excluding hole: PartyMotion.Box)
    -> [PartyMotion.Box]
  {
    [
      box(b.minimum.x, b.minimum.y, hole.minimum.x, b.maximum.y),
      box(hole.maximum.x, b.minimum.y, b.maximum.x, b.maximum.y),
      box(hole.minimum.x, b.minimum.y, hole.maximum.x, hole.minimum.y),
      box(hole.minimum.x, hole.maximum.y, hole.maximum.x, b.maximum.y),
    ]
  }

  private static func box(_ x0: Float, _ z0: Float, _ x1: Float, _ z1: Float) -> PartyMotion.Box {
    PartyMotion.Box(minimum: [x0, z0], maximum: [x1, z1])
  }

  private static func wall(
    _ x0: Float, _ z0: Float, _ x1: Float, _ z1: Float, height: Float = 2.8,
    role: Wall.Role = .shell
  ) -> Wall {
    Wall(bounds: box(x0, z0, x1, z1), height: height, role: role)
  }
}
