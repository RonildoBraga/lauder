import Foundation
import simd

/// The checked export owns authored layout values. Swift owns movement and gameplay policy.
/// Presentation is decoded separately, keeping this reader usable by the standalone pose sampler.
struct WorldDefinition: Decodable, Sendable {
  struct Lighting: Decodable, Sendable {
    struct Light: Decodable, Sendable {
      let direction: [Float]
      let colour: [Float]
      let energy: Float

      private enum CodingKeys: String, CodingKey { case direction, colour, energy }

      init(from decoder: Decoder) throws {
        try WorldDefinition.requireFields(["direction", "colour", "energy"], from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        direction = try values.decode([Float].self, forKey: .direction)
        colour = try values.decode([Float].self, forKey: .colour)
        energy = try values.decode(Float.self, forKey: .energy)
      }

      fileprivate func validate() throws {
        guard direction.count == 3 && direction.allSatisfy(\.isFinite),
          abs(simd_length(SIMD3<Float>(direction[0], direction[1], direction[2])) - 1)
            <= 0.0001,
          colour.count == 3 && colour.allSatisfy({ $0.isFinite && (0...1).contains($0) }),
          energy.isFinite && energy > 0 && energy <= 20
        else { throw Failure.invalid("lighting direction/colour/energy") }
      }
    }

    let version: Int
    let id: String
    let exposure: Float
    let key: Light
    let fill: Light

    private enum CodingKeys: String, CodingKey { case version, id, exposure, key, fill }

    init(from decoder: Decoder) throws {
      try WorldDefinition.requireFields(
        ["version", "id", "exposure", "key", "fill"], from: decoder)
      let values = try decoder.container(keyedBy: CodingKeys.self)
      version = try values.decode(Int.self, forKey: .version)
      id = try values.decode(String.self, forKey: .id)
      exposure = try values.decode(Float.self, forKey: .exposure)
      key = try values.decode(Light.self, forKey: .key)
      fill = try values.decode(Light.self, forKey: .fill)
    }

    func validate() throws {
      guard version == 1 && id == "sunset" && exposure.isFinite && (-4...4).contains(exposure)
      else { throw Failure.invalid("lighting profile/exposure") }
      try key.validate()
      try fill.validate()
    }
  }

  struct Volume: Decodable, Sendable {
    let level: Int
    let bounds: [Float]
  }
  struct Anchors: Decodable, Sendable {
    let heroSpawn: [Float]
    let firstEntry: [Float]
    let secondEntry: [Float]
    let suppliesPosition: [Float]
    let healingPosition: [Float]
    let exitPosition: [Float]
    let shortcutControl: [Float]
  }
  struct Areas: Decodable, Sendable {
    let suppliesArea: [Float]
    let healingArea: [Float]
    let shortcutOpening: [Float]
    let exitArea: [Float]
  }
  struct AnchorLevels: Decodable, Sendable {
    let supplies: Int
    let healing: Int
    let exit: Int
  }
  struct Wall: Decodable, Sendable {
    let bounds: [Float]
    let height: Float
    let role: String
    var runtime: DungeonLayout.Wall {
      let kind: DungeonLayout.Wall.Role
      switch role {
      case "shell": kind = .shell
      case "partition": kind = .partition
      case "perimeter": kind = .perimeter
      default: preconditionFailure("A validated wall needs a known role")
      }
      return .init(bounds: WorldDefinition.rect(bounds), height: height, role: kind)
    }
  }
  struct Storey: Decodable, Sendable {
    let id: Int
    let elevation: Float
    let floors: [[Float]]
    let walls: [Wall]
    var runtime: DungeonLayout.Storey {
      .init(
        id: DungeonLayout.Level(rawValue: id)!, elevation: elevation,
        floors: floors.map(WorldDefinition.rect), walls: walls.map(\.runtime))
    }
  }
  struct Stair: Decodable, Sendable {
    let id: Int
    let from: Int
    let to: Int
    let start: [Float]
    let end: [Float]
    let width: Float
    var corridor: PartyMotion.Box {
      .init(
        minimum: [start[0] - width / 2, min(start[1], end[1])],
        maximum: [start[0] + width / 2, max(start[1], end[1])])
    }
    var runtime: DungeonLayout.Stair {
      .init(
        id: id, from: DungeonLayout.Level(rawValue: from)!,
        to: DungeonLayout.Level(rawValue: to)!, start: WorldDefinition.point(start),
        end: WorldDefinition.point(end), width: width)
    }
  }
  struct Encounter: Decodable, Sendable {
    let id: Int
    let level: Int
    let home: [Float]
    let activation: [Float]
    let leash: Float
    let firstAttack: String
    var runtime: DungeonLayout.Encounter {
      .init(
        id: id, level: DungeonLayout.Level(rawValue: level)!, home: WorldDefinition.point(home),
        activation: WorldDefinition.rect(activation), leash: leash,
        firstAttack: firstAttack == "sweep" ? .sweep : .thrust)
    }
  }
  struct Doorway: Decodable, Sendable {
    let name: String
    let centre: [Float]
    let width: Float
    let alongX: Bool
    let spaces: [String]
    var runtime: DungeonLayout.Doorway {
      .init(
        name: name, centre: WorldDefinition.point(centre), width: width,
        alongX: alongX, spaces: spaces)
    }
  }
  struct Layout: Decodable, Sendable {
    let siteBounds: [Float]
    let buildingBounds: [Float]
    let spaces: [String]
    let interiorVolumes: [Volume]
    let anchors: Anchors
    let areas: Areas
    let anchorLevels: AnchorLevels
    let levels: [Storey]
    let stairs: [Stair]
    let encounters: [Encounter]
    let gate: Wall
    let doorways: [Doorway]
  }
  enum Failure: Error, CustomStringConvertible {
    case invalid(String)
    var description: String {
      switch self {
      case .invalid(let reason): return "Invalid world definition: \(reason)"
      }
    }
  }

  let version: Int
  let id: String
  let layout: Layout
  let lighting: Lighting

  private struct FieldKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
  }

  private static func requireFields(_ expected: Set<String>, from decoder: Decoder) throws {
    let fields = try decoder.container(keyedBy: FieldKey.self).allKeys
    guard Set(fields.map(\.stringValue)) == expected else {
      throw Failure.invalid("lighting fields")
    }
  }

  static let shared: Self = {
    guard let url = Bundle.main.url(forResource: "house-level", withExtension: "json") else {
      preconditionFailure("The required checked house-level resource is missing")
    }
    do { return try load(url: url) } catch {
      preconditionFailure("The required checked house-level resource is invalid: \(error)")
    }
  }()

  static func load(url: URL) throws -> Self {
    let data: Data
    do { data = try Data(contentsOf: url) } catch { throw Failure.invalid("unreadable resource") }
    return try load(data: data)
  }

  static func load(data: Data) throws -> Self {
    guard data.count <= 8 * 1_048_576 else { throw Failure.invalid("oversized resource") }
    let world: Self
    do { world = try JSONDecoder().decode(Self.self, from: data) } catch {
      throw Failure.invalid("JSON/schema could not be decoded")
    }
    try world.validate()
    return world
  }

  static func point(_ values: [Float]) -> SIMD2<Float> { [values[0], values[1]] }
  static func rect(_ values: [Float]) -> PartyMotion.Box {
    .init(minimum: [values[0], values[1]], maximum: [values[2], values[3]])
  }

  func validate() throws {
    func require(_ condition: Bool, _ reason: String) throws {
      if !condition { throw Failure.invalid(reason) }
    }
    func vector(_ values: [Float], count: Int) -> Bool {
      values.count == count && values.allSatisfy { $0.isFinite && abs($0) <= 4096 }
    }
    func rectangle(_ values: [Float]) -> Bool {
      vector(values, count: 4) && values[0] < values[2] && values[1] < values[3]
    }
    func name(_ value: String) -> Bool {
      !value.isEmpty && value.utf8.count <= 96
        && value.utf8.allSatisfy {
          (48...57).contains($0) || (65...90).contains($0)
            || (97...122).contains($0) || [45, 46, 95].contains($0)
        }
    }
    func wall(_ item: Wall) -> Bool {
      rectangle(item.bounds) && item.height.isFinite && item.height > 0 && item.height <= 128
        && ["shell", "partition", "perimeter"].contains(item.role)
    }
    func overlap(_ a: PartyMotion.Box, _ b: PartyMotion.Box) -> Bool {
      min(a.maximum.x, b.maximum.x) - max(a.minimum.x, b.minimum.x) > 0.00001
        && min(a.maximum.y, b.maximum.y) - max(a.minimum.y, b.minimum.y) > 0.00001
    }
    let l = layout
    try require(version == 2 && id == "house", "unsupported schema/world identity")
    try lighting.validate()
    try require(rectangle(l.siteBounds) && rectangle(l.buildingBounds), "site/building bounds")
    let site = Self.rect(l.siteBounds)
    let building = Self.rect(l.buildingBounds)
    try require(
      site.contains(building.minimum) && site.contains(building.maximum), "building outside site")
    try require(
      !l.spaces.isEmpty && l.spaces.count <= 64 && l.spaces.allSatisfy(name)
        && Set(l.spaces).count == l.spaces.count && l.spaces.contains("outdoors"),
      "space identities")
    try require(
      !l.levels.isEmpty && l.levels.count <= 3
        && Set(l.levels.map(\.id)).count == l.levels.count
        && Set(l.levels.map(\.id)).isSubset(of: [-1, 0, 1])
        && l.levels.contains(where: { $0.id == 0 }), "floor identities")
    for storey in l.levels {
      try require(
        storey.elevation.isFinite && abs(storey.elevation) <= 128,
        "floor elevation")
      try require(
        !storey.floors.isEmpty && storey.floors.count <= 256
          && storey.floors.allSatisfy(rectangle), "floor patches")
      try require(
        storey.floors.allSatisfy {
          let bounds = Self.rect($0)
          return site.contains(bounds.minimum) && site.contains(bounds.maximum)
        }, "floor patch outside site")
      try require(
        !storey.walls.isEmpty && storey.walls.count <= 256
          && storey.walls.allSatisfy(wall), "wall geometry/role")
    }
    let levels = Dictionary(uniqueKeysWithValues: l.levels.map { ($0.id, $0) })
    try require(
      zip(l.levels.sorted { $0.id < $1.id }, l.levels.sorted { $0.id < $1.id }.dropFirst())
        .allSatisfy { $0.elevation < $1.elevation }, "ordered distinct floor elevations")
    try require(
      !l.interiorVolumes.isEmpty && l.interiorVolumes.count <= 64,
      "interior volume count")
    try require(
      Set(l.interiorVolumes.map(\.level)) == Set(levels.keys),
      "each house floor needs an interior volume")
    for volume in l.interiorVolumes {
      try require(levels[volume.level] != nil && rectangle(volume.bounds), "interior volume")
      let bounds = Self.rect(volume.bounds)
      try require(
        site.contains(bounds.minimum) && site.contains(bounds.maximum), "interior outside site")
    }
    try require(
      l.stairs.count <= 16 && l.stairs.map(\.id) == Array(0..<l.stairs.count),
      "stable contiguous stair identities")
    for stair in l.stairs {
      try require(
        levels[stair.from] != nil && levels[stair.to] != nil
          && abs(stair.from - stair.to) == 1, "stair floor links")
      try require(
        vector(stair.start, count: 2) && vector(stair.end, count: 2)
          && stair.start[0] == stair.end[0] && abs(stair.start[1] - stair.end[1]) > 0.1
          && stair.width.isFinite && stair.width > 2 * DuelArena.radius + 0.05 && stair.width <= 32,
        "only nonzero Z-aligned stairs with body clearance are supported")
      let corridor = stair.corridor
      try require(
        site.contains(corridor.minimum) && site.contains(corridor.maximum), "stair outside site")
      let higher =
        levels[stair.from]!.elevation > levels[stair.to]!.elevation ? stair.from : stair.to
      try require(
        !levels[higher]!.floors.contains { overlap(Self.rect($0), corridor) },
        "higher floor must preserve the physical stair opening")
      let direction = simd_normalize(Self.point(stair.end) - Self.point(stair.start))
      let landing = DuelArena.radius + PartyMotion.skin + 0.06
      for (level, point) in [
        (stair.from, Self.point(stair.start) - direction * landing),
        (stair.to, Self.point(stair.end) + direction * landing),
      ] {
        try require(
          levels[level]!.floors.contains { Self.rect($0).contains(point) },
          "stair landing lacks floor support")
      }
    }
    try require(wall(l.gate), "gate geometry")
    try require(
      !l.doorways.isEmpty && l.doorways.count <= 64
        && Set(l.doorways.map(\.name)).count == l.doorways.count, "doorway identities")
    for door in l.doorways {
      try require(
        name(door.name) && vector(door.centre, count: 2)
          && door.width.isFinite && door.width > 2 * DuelArena.radius + 0.05 && door.width <= 32,
        "doorway geometry")
      try require(
        door.spaces.count == 2 && Set(door.spaces).count == 2
          && Set(door.spaces).isSubset(of: Set(l.spaces)), "doorway space links")
      let offset: SIMD2<Float> = door.alongX ? [0, 0.8] : [0.8, 0]
      let centre = Self.point(door.centre)
      let motion = PartyMotion(
        radius: DuelArena.radius, obstacles: levels[0]!.walls.map { Self.rect($0.bounds) })
      try require(
        site.contains(centre)
          && motion.canTraverse(from: centre - offset, to: centre + offset),
        "doorway must cross a real open wall gap")
    }
    let gate = Self.rect(l.gate.bounds)
    try require(
      l.doorways.contains { door in
        guard door.spaces.contains("outdoors") else { return false }
        let c = Self.point(door.centre)
        guard gate.contains(c) else { return false }
        return door.alongX
          ? gate.minimum.x <= c.x - door.width / 2 && gate.maximum.x >= c.x + door.width / 2
          : gate.minimum.y <= c.y - door.width / 2 && gate.maximum.y >= c.y + door.width / 2
      }, "closed gate must span an exterior portal")
    let a = l.anchors
    let points = [
      a.heroSpawn, a.firstEntry, a.secondEntry, a.suppliesPosition, a.healingPosition,
      a.exitPosition,
      a.shortcutControl,
    ]
    try require(
      points.allSatisfy { vector($0, count: 2) && site.contains(Self.point($0)) },
      "authored anchor outside site")
    try require(
      levels[l.anchorLevels.supplies] != nil && levels[l.anchorLevels.healing] != nil
        && levels[l.anchorLevels.exit] != nil,
      "anchor floor links")
    try require(
      [l.areas.suppliesArea, l.areas.healingArea, l.areas.shortcutOpening, l.areas.exitArea]
        .allSatisfy(rectangle),
      "interaction areas")
    try require(
      [l.areas.suppliesArea, l.areas.healingArea, l.areas.shortcutOpening, l.areas.exitArea]
        .allSatisfy {
          let bounds = Self.rect($0)
          return site.contains(bounds.minimum) && site.contains(bounds.maximum)
        }, "interaction area outside site")
    try require(
      Self.rect(l.areas.suppliesArea).contains(Self.point(a.suppliesPosition))
        && Self.rect(l.areas.healingArea).contains(Self.point(a.healingPosition))
        && Self.rect(l.areas.exitArea).contains(Self.point(a.exitPosition)),
      "interaction anchor/area mismatch")
    try require(
      l.encounters.count <= 64 && Set(l.encounters.map(\.id)).count == l.encounters.count,
      "encounter identities")
    for encounter in l.encounters {
      try require(
        encounter.id >= 0 && encounter.id < 1024 && levels[encounter.level] != nil
          && vector(encounter.home, count: 2) && rectangle(encounter.activation)
          && encounter.leash.isFinite && encounter.leash > 0 && encounter.leash <= 1024
          && ["sweep", "thrust"].contains(encounter.firstAttack), "encounter definition")
    }
    func supported(_ values: [Float], at level: Int) -> Bool {
      let point = Self.point(values)
      let floor = levels[level]!
      var obstacles = floor.walls.map { Self.rect($0.bounds) }
      obstacles += l.stairs.filter { $0.from == level || $0.to == level }.map(\.corridor)
      if level == 0 { obstacles.append(gate) }
      return floor.floors.contains { Self.rect($0).contains(point) }
        && PartyMotion(radius: DuelArena.radius, obstacles: obstacles).canTraverse(
          from: point, to: point)
    }
    try require(supported(a.heroSpawn, at: 0), "hero spawn lacks clear supported ground")
    for (point, level) in [
      (a.firstEntry, 0), (a.secondEntry, 0),
      (a.suppliesPosition, l.anchorLevels.supplies),
      (a.healingPosition, l.anchorLevels.healing), (a.exitPosition, l.anchorLevels.exit),
      (a.shortcutControl, 0),
    ] {
      try require(supported(point, at: level), "interaction anchor lacks clear supported floor")
    }
    for encounter in l.encounters {
      try require(
        supported(encounter.home, at: encounter.level), "encounter home lacks clear supported floor"
      )
    }
  }
}
