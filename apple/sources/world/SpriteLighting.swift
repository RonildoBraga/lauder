import Foundation
import simd

/// A baked RGB tint field, not runtime lights. Rules retain room and stair authority.
struct SpriteLighting: Decodable, Sendable {
  struct Floor: Decodable, Sendable {
    let level: Int
    let origin: [Float]
    let cellSize: Float
    let width: Int
    let height: Int
    let colours: [[Float]]
    let valid: [Bool]
  }

  let version: Int
  let outsideColour: [Float]
  let minimum: Float
  let floors: [Floor]

  static func load(bundle: Bundle = .main) throws -> Self {
    guard let url = bundle.url(forResource: "sprite-lighting", withExtension: "json") else {
      throw SpriteAtlas.Failure.invalid("missing sprite lighting")
    }
    return try load(data: Data(contentsOf: url))
  }

  static func load(data: Data) throws -> Self {
    guard data.count <= 2_097_152 else {
      throw SpriteAtlas.Failure.invalid("oversized sprite lighting")
    }
    let value = try JSONDecoder().decode(Self.self, from: data)
    try value.validate()
    return value
  }

  func validate() throws {
    func colour(_ value: [Float]) -> Bool {
      value.count == 3 && value.allSatisfy { $0.isFinite && (0...1).contains($0) }
    }
    guard version == 1, colour(outsideColour), minimum.isFinite, (0...1).contains(minimum),
      floors.count == DungeonLayout.Level.allCases.count,
      Set(floors.map(\.level)) == Set(DungeonLayout.Level.allCases.map(\.rawValue))
    else { throw SpriteAtlas.Failure.invalid("sprite lighting header/floors") }
    for floor in floors {
      guard floor.origin.count == 2,
        floor.origin.allSatisfy({ $0.isFinite && abs($0) <= 100 }),
        floor.cellSize.isFinite, (0.1...2).contains(floor.cellSize),
        (2...128).contains(floor.width), (2...128).contains(floor.height),
        floor.width * floor.height <= 10_000,
        floor.colours.count == floor.width * floor.height,
        floor.valid.count == floor.colours.count, floor.valid.contains(true),
        floor.colours.allSatisfy(colour)
      else { throw SpriteAtlas.Failure.invalid("sprite lighting grid") }
    }
  }

  func colour(for fighter: DuelFighter, inside: Bool, shortcutOpen: Bool) -> SIMD3<Float> {
    guard inside else { return vector(outsideColour) }
    guard let stairID = fighter.location.stair else {
      return sample(at: fighter.position, level: fighter.location.level, shortcutOpen: shortcutOpen)
    }
    let stair = DungeonLayout.stairs[stairID]
    // Sample the two landings rather than invalid cells inside the authored stair holes.
    let fromStep = floors.first { $0.level == stair.from.rawValue }!.cellSize
    let toStep = floors.first { $0.level == stair.to.rawValue }!.cellSize
    let from = sample(
      at: stair.start - stair.direction * fromStep, level: stair.from, shortcutOpen: shortcutOpen)
    let to = sample(
      at: stair.end + stair.direction * toStep, level: stair.to, shortcutOpen: shortcutOpen)
    let progress = min(1, max(0, stair.progress(at: fighter.position)))
    return from + (to - from) * progress
  }

  func sample(at point: SIMD2<Float>, level: DungeonLayout.Level, shortcutOpen: Bool) -> SIMD3<
    Float
  > {
    let dark = SIMD3<Float>(repeating: minimum)
    guard point.x.isFinite, point.y.isFinite,
      let grid = floors.first(where: { $0.level == level.rawValue })
    else { return dark }
    let origin = SIMD2(grid.origin[0], grid.origin[1])
    let local = simd_clamp(
      (point - origin) / grid.cellSize, .zero, SIMD2(Float(grid.width - 1), Float(grid.height - 1)))
    let x = min(grid.width - 2, max(0, Int(floor(local.x))))
    let z = min(grid.height - 2, max(0, Int(floor(local.y))))
    let u = min(1, max(0, local.x - Float(x)))
    let v = min(1, max(0, local.y - Float(z)))
    let candidates = [
      (x, z, (1 - u) * (1 - v)), (x + 1, z, u * (1 - v)),
      (x, z + 1, (1 - u) * v), (x + 1, z + 1, u * v),
    ]
    let motion = DuelSpace.house(shortcutOpen: shortcutOpen).collision(at: .init(level: level))
    var result = SIMD3<Float>.zero
    var weight: Float = 0
    for (column, row, amount) in candidates where amount > 0 {
      let index = row * grid.width + column
      let samplePoint = origin + SIMD2(Float(column), Float(row)) * grid.cellSize
      guard grid.valid[index], motion.hasClearSegment(from: point, to: samplePoint) else {
        continue
      }
      result += vector(grid.colours[index]) * amount
      weight += amount
    }
    return weight > 0 ? simd_max(dark, result / weight) : dark
  }

  private func vector(_ values: [Float]) -> SIMD3<Float> {
    simd_max(SIMD3(repeating: minimum), SIMD3(values[0], values[1], values[2]))
  }

  struct TintState {
    private var membership = InteriorMembership()
    private(set) var colour: SIMD3<Float>?

    mutating func update(
      fighter: DuelFighter, lighting: SpriteLighting, shortcutOpen: Bool,
      inside: Bool? = nil, deltaTime: Float
    ) -> SIMD3<Float> {
      if inside == nil {
        membership.update(position: fighter.position, level: fighter.location.level)
      }
      let target = lighting.colour(
        for: fighter, inside: inside ?? membership.inside, shortcutOpen: shortcutOpen)
      if let before = colour, deltaTime.isFinite, deltaTime > 0 {
        colour = before + (target - before) * (1 - exp(-min(deltaTime, 0.2) / 0.15))
      } else {
        colour = target
      }
      return colour!
    }
  }
}
